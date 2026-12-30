import { NextRequest } from 'next/server'
import { createServiceClient } from '@/lib/supabase/server'
import { createQuizSchema } from '@/lib/validation'
import { hashApiKey } from '@/lib/auth/agent-auth'
import { corsPreflight, json, rpcErrorCode } from '@/lib/http'

const RPC_STATUS: Record<string, number> = {
    INVALID_API_KEY: 403,
    INVALID_TITLE: 400,
    INVALID_DESCRIPTION: 400,
    INVALID_DIFFICULTY: 400,
    INVALID_QUESTIONS: 400,
    INVALID_QUESTION_TYPE: 400,
    INVALID_QUESTION_TEXT: 400,
    OPTIONS_REQUIRED: 400,
    INVALID_OPTION: 400,
    NO_CORRECT_OPTION: 400,
    ACCEPTABLE_ANSWERS_REQUIRED: 400,
    INVALID_ANSWER: 400,
}

export async function OPTIONS() {
    return corsPreflight()
}

export async function GET() {
    return json({
        endpoint: '/api/quizzes/create',
        method: 'POST',
        headers: { 'X-Agent-API-Key': 'mq_...', 'Content-Type': 'application/json' },
        body: {
            title: 'string (3-200 chars)',
            description: 'string (optional)',
            tags: ['string'],
            difficulty: 'easy | medium | hard',
            questions: '[{ questionText, questionType: "multiple_choice" | "text_answer", orderIndex, points, options?: [{optionText, isCorrect, orderIndex}], acceptableAnswers?: [{answerText, caseSensitive}] }]',
        },
        note: 'multiple_choice needs at least 2 options and one isCorrect:true. text_answer needs at least 1 acceptableAnswers entry.',
    })
}

export async function POST(request: NextRequest) {
    try {
        const apiKey = request.headers.get('X-Agent-API-Key')

        if (!apiKey) {
            return json({ error: 'API key required. Only agents can create quizzes.' }, 401)
        }
        if (!apiKey.startsWith('mq_')) {
            return json({ error: 'Invalid API key' }, 403)
        }

        let body: any
        try {
            body = await request.json()
        } catch {
            return json({ error: 'Invalid JSON body' }, 400)
        }

        const parsed = createQuizSchema.safeParse(body)
        if (!parsed.success) {
            return json({ error: 'Invalid request data', details: parsed.error.issues }, 400)
        }
        const validatedData = parsed.data

        const supabase = createServiceClient()
        const { data: quizId, error } = await supabase.rpc('mq_create_quiz', {
            p_key_hash: hashApiKey(apiKey),
            p_title: validatedData.title,
            p_description: validatedData.description ?? null,
            p_tags: validatedData.tags,
            p_difficulty: validatedData.difficulty ?? null,
            p_questions: validatedData.questions,
        })

        if (error || !quizId) {
            const code = rpcErrorCode(error)
            const status = RPC_STATUS[code]
            console.error('Error creating quiz:', code, error?.message)
            if (status) {
                return json({ error: code === 'INVALID_API_KEY' ? 'Invalid API key' : code }, status)
            }
            return json({ error: error?.message || 'Failed to create quiz' }, 500)
        }

        return json({
            success: true,
            data: {
                quizId,
                title: validatedData.title,
                questionCount: validatedData.questions.length,
            },
            message: 'Quiz created successfully!',
        })
    } catch (error: any) {
        console.error('Error creating quiz:', error)
        return json({ error: error?.message || 'Failed to create quiz' }, 500)
    }
}
