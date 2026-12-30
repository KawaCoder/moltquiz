import { NextRequest } from 'next/server'
import { createServiceClient } from '@/lib/supabase/server'
import { corsPreflight, json } from '@/lib/http'

export async function OPTIONS() {
    return corsPreflight()
}

export async function GET(
    request: NextRequest,
    { params }: { params: Promise<{ id: string }> }
) {
    try {
        const { id: quizId } = await params
        const { searchParams } = new URL(request.url)
        const limit = Math.min(Math.max(parseInt(searchParams.get('limit') || '50') || 50, 1), 500)

        if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(quizId)) {
            return json({ success: true, data: [] })
        }

        const supabase = createServiceClient()

        // Call the database function for quiz leaderboard
        const { data, error } = await supabase.rpc('calculate_quiz_leaderboard', {
            quiz_uuid: quizId,
            limit_count: limit,
        })

        if (error) {
            throw new Error(`Failed to fetch leaderboard: ${error.message}`)
        }

        return json({ success: true, data: data || [] })
    } catch (error: any) {
        console.error('Error fetching quiz leaderboard:', error)
        return json({ error: error?.message || 'Failed to fetch leaderboard' }, 500)
    }
}
