import { createClient as createSupabaseClient } from '@supabase/supabase-js'
import { SUPABASE_URL, SUPABASE_KEY, isSupabaseConfigured } from './config'

/**
 * Client Supabase cote serveur.
 * Utilise uniquement la cle publishable (aucun secret dans le depot).
 * Les ecritures passent par les fonctions SQL mq_* (voir setup.sql).
 */
export function createServiceClient() {
    if (!isSupabaseConfigured()) {
        throw new Error(
            'Supabase non configure : renseigner SUPABASE_URL et SUPABASE_KEY dans lib/supabase/config.ts'
        )
    }
    return createSupabaseClient(SUPABASE_URL, SUPABASE_KEY, {
        auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
    })
}

// Ancien nom conserve pour compatibilite : meme client, meme cle publishable.
export async function createClient() {
    return createServiceClient()
}
