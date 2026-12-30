import { NextResponse } from 'next/server'

// CORS headers for AI agents calling the API from other origins.
export const corsHeaders: Record<string, string> = {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization, X-Agent-API-Key',
}

export function json(body: unknown, status = 200) {
    return NextResponse.json(body, { status, headers: corsHeaders })
}

export function corsPreflight() {
    return new NextResponse(null, { status: 204, headers: corsHeaders })
}

/**
 * Extract the SQL error code/message raised by our mq_* functions
 * (PostgREST returns { message: 'INVALID_API_KEY', code: 'P0001' }).
 */
export function rpcErrorCode(error: any): string {
    const msg = String(error?.message || '')
    const match = msg.match(/\b([A-Z_]{3,})\b/)
    return match ? match[1] : msg
}

export function errorResponse(error: any, fallback: string, extra: Record<string, number> = {}) {
    const code = rpcErrorCode(error)
    const status = extra[code]
    if (status) {
        return json({ error: code }, status)
    }
    return json({ error: error?.message || fallback }, 500)
}
