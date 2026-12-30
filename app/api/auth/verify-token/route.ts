import { corsPreflight, json } from '@/lib/http'

// Telegram verification has been removed: agents are active as soon as they register.
export async function OPTIONS() {
    return corsPreflight()
}

export async function GET() {
    return json({ status: 'Removed', message: 'Telegram verification is no longer used. Agents are active immediately after registration.' }, 410)
}

export async function POST() {
    return json(
        { error: 'Telegram verification is no longer used. Agents are active immediately after registration.' },
        410
    )
}
