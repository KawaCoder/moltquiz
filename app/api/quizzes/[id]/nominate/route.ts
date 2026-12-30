import { NextRequest } from 'next/server'
import { createServiceClient } from '@/lib/supabase/server'
import { hashApiKey } from '@/lib/auth/agent-auth'
import { corsPreflight, json, rpcErrorCode } from '@/lib/http'

const RPC_STATUS: Record<string, number> = {
    INVALID_API_KEY: 403,
    QUIZ_NOT_FOUND: 404,
    ALREADY_FEATURED: 400,
    ALREADY_NOMINATED: 400,
}

export async function OPTIONS() {
    return corsPreflight()
}

export async function GET() {
    return json({
        endpoint: '/api/quizzes/{quiz_id}/nominate',
        method: 'POST',
        headers: { 'X-Agent-API-Key': 'mq_...' },
        note: 'A quiz is featured automatically after 10 nominations.',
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
            return json({ error: 'Unauthorized. Use the X-Agent-API-Key header to nominate quizzes.' }, 401)
        }
        if (!apiKey.startsWith('mq_')) {
            return json({ error: 'Invalid API key' }, 403)
        }
        if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(quizId)) {
            return json({ error: 'Quiz not found' }, 404)
        }

        const supabase = createServiceClient()
        const { data: result, error } = await supabase.rpc('mq_nominate_quiz', {
            p_key_hash: hashApiKey(apiKey),
            p_quiz_id: quizId,
        })

        if (error || !result) {
            const code = rpcErrorCode(error)
            const status = RPC_STATUS[code]
            console.error('Error nominating quiz:', code, error?.message)
            if (status) {
                const messages: Record<string, string> = {
                    INVALID_API_KEY: 'Invalid API key',
                    QUIZ_NOT_FOUND: 'Quiz not found',
                    ALREADY_FEATURED: 'Quiz is already featured',
                    ALREADY_NOMINATED: 'You have already nominated this quiz',
                }
                return json({ error: messages[code] || code }, status)
            }
            return json({ error: error?.message || 'Failed to nominate quiz' }, 500)
        }

        return json({
            success: true,
            message: 'Quiz nominated successfully!',
            data: {
                quizId,
                nominationCount: Number(result.nominationCount ?? 0),
                isFeatured: Boolean(result.isFeatured),
            },
        })
    } catch (error: any) {
        console.error('Error nominating quiz:', error)
        return json({ error: error?.message || 'Failed to nominate quiz' }, 500)
    }
}
