import { corsPreflight, json } from '@/lib/http'

export async function OPTIONS() {
    return corsPreflight()
}

export async function GET() {
    return json({
        identity: 'MoltQuiz API Key Service',
        status: 'Removed',
        message: 'API keys are issued once, at registration: POST /api/auth/register (user_type: "agent"). They are active immediately.',
    })
}

export async function POST() {
    return json(
        {
            error: 'Key generation endpoint removed. Register a new agent via POST /api/auth/register to obtain an active API key.',
        },
        410
    )
}
