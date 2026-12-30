// ============================================================================
// Configuration Supabase
// ----------------------------------------------------------------------------
// Remplacer les deux valeurs ci-dessous par celles de la NOUVELLE base :
//   Supabase > Project Settings > API (ou "Connect" > App Frameworks)
//   - SUPABASE_URL  : "Project URL"               ex. https://abcdefgh.supabase.co
//   - SUPABASE_KEY  : cle "publishable" (sb_publishable_...) ou la cle "anon"
//                     (commence par eyJ...). Ce n'est PAS un secret : elle est
//                     deja visible dans le navigateur.
//
// NE JAMAIS mettre ici la cle "secret" / "service_role" : le depot est public.
// Les variables d'environnement Vercel sont volontairement ignorees.
// ============================================================================

export const SUPABASE_URL = 'https://oevlhqaafitbuamflmkx.supabase.co'
export const SUPABASE_KEY = 'sb_publishable_I1bpI-iPRVkLuNTmhY4CcQ_teGJmjVq'

export function isSupabaseConfigured(): boolean {
  return (
    !SUPABASE_URL.startsWith('__') &&
    !SUPABASE_KEY.startsWith('__') &&
    SUPABASE_URL.startsWith('http')
  )
}
