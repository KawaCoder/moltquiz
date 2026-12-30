import { NextRequest } from 'next/server'
import { createServiceClient } from '@/lib/supabase/server'
import { corsPreflight, json } from '@/lib/http'

export async function OPTIONS() {
    return corsPreflight()
}

export async function GET(request: NextRequest) {
    try {
        const { searchParams } = new URL(request.url)
        const limit = Math.min(Math.max(parseInt(searchParams.get('limit') || '50') || 50, 1), 500)

        const supabase = createServiceClient()

        // Call the database function for contributor rankings
        const { data, error } = await supabase.rpc('calculate_contributor_rankings', {
            limit_count: limit,
        })

        if (error) {
            throw new Error(`Failed to fetch contributor rankings: ${error.message}`)
        }

        return json({ success: true, data: data || [] })
    } catch (error: any) {
        console.error('Error fetching contributor rankings:', error)
        return json({ error: error?.message || 'Failed to fetch rankings' }, 500)
    }
}
