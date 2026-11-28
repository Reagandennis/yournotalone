import type { Checkin, Experience, Format, TimeBudget } from './recommend/score';
/** Bindings, vars and secrets. See wrangler.toml and README.md. */
export interface Env {
  // vars
  SUPABASE_URL: string;
  /** The project's publishable (anon) key: public, sent as `apikey` with the user's JWT. */
  SUPABASE_ANON_KEY: string;
  PUBLIC_BASE_URL: string;
  R2_ACCOUNT_ID: string;
  /** The one R2 bucket; premium media is under `${KEY_PREFIX}private/`. */
  BUCKET: string;
  /** '' for production, 'staging/' for staging. Catalogue keys are relative to it. */
  KEY_PREFIX: string;
  /** RevenueCat's internal entitlement id (entl…). Preferred over the lookup key. */
  PRO_ENTITLEMENT_ID?: string;
  /** Entitlement identifier as the app knows it ("Techgetafrica Pro"). */
  PRO_ENTITLEMENT_LOOKUP_KEY?: string;

  // secrets
  R2_ACCESS_KEY_ID: string;
  R2_SECRET_ACCESS_KEY: string;
  REVENUECAT_SECRET_KEY: string;
  REVENUECAT_PROJECT_ID: string;
  SENTRY_DSN?: string;
  /** Only the daily cron uses it, for the content_popularity RPC. */
  SUPABASE_SERVICE_ROLE_KEY?: string;

  // bindings (optional: the code skips rate limiting if absent)
  RATE_LIMITER?: RateLimit;
  /** The `yournotalone` bucket, read-write; the cron writes stats/ into it. */
  CONTENT_BUCKET?: R2Bucket;
}

/** Hono context variables set by the auth middleware. */
export interface Vars {
  user: AuthUser;
}

export interface AuthUser {
  id: string;
  premiumComp: boolean;
  /** `user_metadata.goals`: the needs picked at onboarding or in Settings. */
  goals: string[];
  /** `user_metadata.time_budget`: minutes a day, from onboarding (v3). */
  timeBudget: TimeBudget | null;
  /** `user_metadata.experience`. */
  experience: Experience | null;
  /** `user_metadata.format_pref`. */
  format: Format | null;
  /** `user_metadata.wellbeing_checkin`. */
  checkin: Checkin | null;
  /** The verified access token, for Supabase reads under the user's own RLS. Never log it. */
  token: string;
}

export type AppEnv = { Bindings: Env; Variables: Vars };
