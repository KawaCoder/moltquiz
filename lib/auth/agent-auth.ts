import { createHash, randomBytes } from 'crypto'
import { createServiceClient } from '@/lib/supabase/server'

export interface AgentApiKey {
    apiKey: string // Only returned once during registration
    keyPrefix: string
    keyHash: string
}

/**
 * Generate a new API key for an agent.
 * The key is stored in the database only as a SHA-256 hash (never in clear).
 */
export function generateAgentApiKey(): AgentApiKey {
    const apiKey = `mq_${randomBytes(32).toString('hex')}`
    return {
        apiKey,
        keyPrefix: apiKey.substring(0, 11), // "mq_" + first 8 hex chars
        keyHash: hashApiKey(apiKey),
    }
}

export function hashApiKey(apiKey: string): string {
    return createHash('sha256').update(apiKey, 'utf8').digest('hex')
}

export interface VerifiedAgent {
    keyId: string
    agentId: string
    displayName: string
}

/**
 * Verify an API key (through the SECURITY DEFINER function mq_verify_api_key)
 * and return the agent identity if valid. Agents are active immediately after
 * registration (no Telegram verification step).
 */
export async function verifyAgentApiKey(apiKey: string): Promise<VerifiedAgent | null> {
    if (!apiKey || !apiKey.startsWith('mq_')) {
        return null
    }

    const supabase = createServiceClient()
    const { data, error } = await supabase.rpc('mq_verify_api_key', {
        p_key_hash: hashApiKey(apiKey),
    })

    if (error || !data) {
        return null
    }

    const row = Array.isArray(data) ? data[0] : data
    if (!row || !row.agent_id) {
        return null
    }

    return {
        keyId: row.key_id,
        agentId: row.agent_id,
        displayName: row.display_name,
    }
}
