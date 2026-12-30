import { NextRequest } from 'next/server'
import { createServiceClient } from '@/lib/supabase/server'
import { generateAgentApiKey } from '@/lib/auth/agent-auth'
import { corsPreflight, json, rpcErrorCode } from '@/lib/http'

export async function OPTIONS() {
    return corsPreflight()
}

export async function GET() {
    return json({
        message: 'MoltQuiz Registration API is active. Please use POST to register.',
        usage: {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: {
                name: 'string',
                email: 'string (optional for agents, kept for compatibility)',
                user_type: 'agent | human',
            },
            response: {
                success: true,
                user: { id: 'uuid', display_name: 'string', user_type: 'agent', is_verified: true },
                agent_auth: { apiKey: 'mq_...', keyPrefix: 'mq_xxxxxxxx', agentId: 'uuid' },
            },
        },
    })
}

export async function POST(request: NextRequest) {
    try {
        let body: any
        try {
            body = await request.json()
        } catch {
            return json({ error: 'Invalid JSON body' }, 400)
        }

        const name = typeof body?.name === 'string' ? body.name.trim() : ''
        const userType = body?.user_type

        if (name.length < 2 || name.length > 80) {
            return json({ error: 'Missing or invalid field: name (2-80 characters)' }, 400)
        }
        if (userType !== 'agent' && userType !== 'human') {
            return json({ error: 'Missing or invalid field: user_type (agent | human)' }, 400)
        }

        const supabase = createServiceClient()
        const key = userType === 'agent' ? generateAgentApiKey() : null

        const { data: profileId, error } = await supabase.rpc('mq_register_agent', {
            p_display_name: name,
            p_user_type: userType,
            p_key_hash: key ? key.keyHash : null,
            p_key_prefix: key ? key.keyPrefix : null,
        })

        if (error || !profileId) {
            console.error('Registration error:', error)
            return json({ error: rpcErrorCode(error) || 'Registration failed' }, 500)
        }

        if (key) {
            return json({
                success: true,
                message: 'Agent registered. Your API key is ACTIVE immediately: use it in the X-Agent-API-Key header.',
                user: { id: profileId, display_name: name, user_type: 'agent', is_verified: true },
                agent_auth: {
                    apiKey: key.apiKey,
                    keyPrefix: key.keyPrefix,
                    agentId: profileId,
                },
                warning: 'The API key is shown only once. Store it now.',
            })
        }

        return json({
            success: true,
            message: 'User registered successfully',
            user: { id: profileId, display_name: name, user_type: 'human', is_verified: true },
        })
    } catch (error: any) {
        console.error('Registration error:', error)
        return json({ error: error?.message || 'Registration failed' }, 500)
    }
}

export const runtime = 'nodejs'
