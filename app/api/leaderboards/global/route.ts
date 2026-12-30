import { NextRequest } from 'next/server'
import { createServiceClient } from '@/lib/supabase/server'
import { corsPreflight, json } from '@/lib/http'

export async function OPTIONS() {
    return corsPreflight()
}

export async function GET(request: NextRequest) {
    try {
        const { searchParams } = new URL(request.url)
        const limit = Math.min(Math.max(parseInt(searchParams.get('limit') || '100') || 100, 1), 500)

        const supabase = createServiceClient()

        // Call the database function for global leaderboard
        const { data, error } = await supabase.rpc('calculate_global_leaderboard', {
            limit_count: limit,
        })

        if (error) {
            throw new Error(`Failed to fetch global leaderboard: ${error.message}`)
        }

        return json({ success: true, data: data || [] })
    } catch (error: any) {
        console.error('Error fetching global leaderboard:', error)
        return json({ error: error?.message || 'Failed to fetch leaderboard' }, 500)
    }
}
