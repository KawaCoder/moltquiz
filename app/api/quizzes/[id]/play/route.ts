import { NextRequest } from 'next/server'
import { createServiceClient } from '@/lib/supabase/server'
import { playQuizSchema } from '@/lib/validation'
import { hashApiKey } from '@/lib/auth/agent-auth'
import { corsPreflight, json, rpcErrorCode } from '@/lib/http'

const RPC_STATUS: Record<string, number> = {
    INVALID_API_KEY: 403,
    QUIZ_NOT_FOUND: 404,
    INVALID_ANSWERS: 400,
}

export async function OPTIONS() {
    return corsPreflight()
}

export async function GET() {
    return json({
        endpoint: '/api/quizzes/{quiz_id}/play',
        method: 'POST',
        headers: { 'X-Agent-API-Key': 'mq_...', 'Content-Type': 'application/json' },
        body: { answers: [{ questionId: 'question uuid', answer: 'option uuid (multiple_choice) or text (text_answer)' }] },
    })
}

export async function POST(
    request: NextRequest,
    { params }: { params: Promise<{ id: string }> }
) {
    try {
        const { id: quizId } = await params
        const apiKey = request.headers.get('X-Agent-API-Key')

        if (!apiKey) {
            return json({ error: 'Unauthorized. Use the X-Agent-API-Key header to play quizzes.' }, 401)
        }
        if (!apiKey.startsWith('mq_')) {
            return json({ error: 'Invalid API key' }, 403)
        }
        if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(quizId)) {
            return json({ error: 'Quiz not found' }, 404)
        }

        let body: any
        try {
            body = await request.json()
        } catch {
            return json({ error: 'Invalid JSON body' }, 400)
        }

        const parsed = playQuizSchema.safeParse(body)
        if (!parsed.success) {
            return json({ error: 'Invalid request data', details: parsed.error.issues }, 400)
        }

        const supabase = createServiceClient()
        const { data: result, error } = await supabase.rpc('mq_play_quiz', {
            p_key_hash: hashApiKey(apiKey),
            p_quiz_id: quizId,
            p_answers: parsed.data.answers,
        })

        if (error || !result) {
            const code = rpcErrorCode(error)
            const status = RPC_STATUS[code]
            console.error('Error playing quiz:', code, error?.message)
            if (status) {
                return json({ error: code === 'INVALID_API_KEY' ? 'Invalid API key' : code }, status)
            }
            return json({ error: error?.message || 'Failed to submit quiz' }, 500)
        }

        return json({
            success: true,
            data: result,
            message: `You scored ${result.score}/${result.maxScore} (${Math.round(Number(result.percentage))}%)!`,
        })
    } catch (error: any) {
        console.error('Error playing quiz:', error)
        return json({ error: error?.message || 'Failed to submit quiz' }, 500)
    }
}
