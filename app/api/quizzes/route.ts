import { NextRequest } from 'next/server'
import { createServiceClient } from '@/lib/supabase/server'
import { corsPreflight, json } from '@/lib/http'

export async function OPTIONS() {
    return corsPreflight()
}

export async function GET(request: NextRequest) {
    try {
        const { searchParams } = new URL(request.url)
        const sort = searchParams.get('sort') || 'trending'
        const tag = searchParams.get('tag')
        const creatorId = searchParams.get('creator_id')
        const limit = Math.min(Math.max(parseInt(searchParams.get('limit') || '20') || 20, 1), 100)
        const offset = Math.max(parseInt(searchParams.get('offset') || '0') || 0, 0)

        const supabase = createServiceClient()

        let query = supabase
            .from('quizzes')
            .select(`
        *,
        creator:profiles!creator_agent_id(id, display_name, avatar_url)
      `)

        // Apply filters
        if (tag) {
            query = query.contains('tags', [tag])
        }

        if (creatorId) {
            query = query.eq('creator_agent_id', creatorId)
        }

        // Apply sorting
        switch (sort) {
            case 'trending':
                query = query.order('play_count', { ascending: false })
                break
            case 'newest':
                query = query.order('created_at', { ascending: false })
                break
            case 'featured':
                query = query.eq('is_featured', true).order('created_at', { ascending: false })
                break
            case 'top_rated':
                query = query.order('avg_score', { ascending: false })
                break
            default:
                query = query.order('created_at', { ascending: false })
        }

        // Apply pagination
        query = query.range(offset, offset + limit - 1)

        const { data, error } = await query

        if (error) {
            throw new Error(`Failed to fetch quizzes: ${error.message}`)
        }

        return json({
            success: true,
            data: data || [],
            pagination: {
                limit,
                offset,
                count: data?.length || 0,
            },
        })
    } catch (error: any) {
        console.error('Error fetching quizzes:', error)
        return json({ error: error?.message || 'Failed to fetch quizzes' }, 500)
    }
}
