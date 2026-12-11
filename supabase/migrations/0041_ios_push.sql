-- 0041: therapy-session news reaches iPhones the moment it happens.
--
-- Session news (booked, changed, cancelled, missed, reminders) waits in
-- app_notifications (0010) until a phone collects it with its install key.
-- Android checks about every 15 minutes in the background. iOS lets an app
-- run in the background only when iOS chooses, which can be hours, so an
-- iPhone heard about a booked or moved session only once the app was
-- opened — the emails were the on-time channel.
--
-- Now each new notification is also pushed to the person's iPhones through
-- Apple's push service (APNs) directly: no Firebase, no push SDK.
--
--   • The app hands over its APNs device token with its install key, plus
--     the language and time zone it shows (set_notification_device_push),
--     so the words can be the app's own.
--   • A trigger on app_notifications asks the session-push Edge Function
--     to send it (pg_net, after the insert commits).
--   • session_push_targets() names the iPhones that still need it; the
--     function writes the words per phone and sends them; session_push_done()
--     records what went, and forgets tokens Apple says are dead.
--   • device_session_sync() marks pushed news, so the app doesn't show it a
--     second time, and remembers what each phone has collected, so news a
--     phone already has isn't pushed to it.
--
-- Setup (docs/IOS_PUSH.md): Vault secrets session_push_secret (and
-- optionally session_push_url); Edge Function secrets SESSION_PUSH_SECRET
-- (same value), APNS_KEY_ID, APNS_PRIVATE_KEY; deploy session-push with
-- --no-verify-jwt. Without the Vault secret nothing is pushed and
-- everything works as before.
--
-- Run after 0040. Safe to re-run.

-- ── Devices ──────────────────────────────────────────────────────────

alter table public.notification_devices
  add column if not exists apns_token text,
  add column if not exists apns_env text,
  add column if not exists locale text,
  add column if not exists time_zone text,
  -- The newest notification this install has collected through
  -- device_session_sync(): anything up to here, it already has.
  add column if not exists collected_through bigint not null default 0;

alter table public.notification_devices
  drop constraint if exists notification_devices_apns_env_check;
alter table public.notification_devices
  add constraint notification_devices_apns_env_check
  check (apns_env is null or apns_env in ('sandbox', 'production'));

-- One phone, one row: a token moves to whichever install last claimed it.
create unique index if not exists notification_devices_apns_token_key
  on public.notification_devices (apns_token)
  where apns_token is not null;

-- ── What was pushed to which phone ───────────────────────────────────

create table if not exists public.app_notification_pushes (
  notification_id bigint not null
    references public.app_notifications (id) on delete cascade,
  key_hash text not null
    references public.notification_devices (key_hash) on delete cascade,
  pushed_at timestamptz not null default now(),
  primary key (notification_id, key_hash)
);

create index if not exists app_notification_pushes_key_idx
  on public.app_notification_pushes (key_hash, notification_id);

alter table public.app_notification_pushes enable row level security;
-- No policies: only the functions below touch it.

-- Finding a session's booking when a reminder comes (session_push_targets).
create index if not exists app_notifications_user_request_idx
  on public.app_notifications (user_id, (data ->> 'request_id'), created_at)
  where kind in ('session_booked', 'session_changed');

-- ── For the app ──────────────────────────────────────────────────────

-- The signed-in app's APNs token for its install key, with the language
-- and IANA time zone it shows, so pushes read like its own notifications.
-- A null token turns pushes off for this install. Only the caller's own
-- install is touched; an unknown key changes nothing.
create or replace function public.set_notification_device_push(
  p_key text,
  p_token text,
  p_env text default 'production',
  p_locale text default null,
  p_time_zone text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
  v_hash text := encode(sha256(convert_to(coalesce(p_key, ''), 'UTF8')), 'hex');
  v_token text := lower(nullif(btrim(coalesce(p_token, '')), ''));
  v_env text := coalesce(nullif(btrim(coalesce(p_env, '')), ''), 'production');
  v_locale text := nullif(btrim(coalesce(p_locale, '')), '');
  v_zone text := nullif(btrim(coalesce(p_time_zone, '')), '');
begin
  if v_me is null then
    raise exception 'Not signed in' using errcode = '42501';
  end if;
  if v_token is not null and v_token !~ '^[0-9a-f]{64,200}$' then
    raise exception 'That push token isn''t valid.' using errcode = '22023';
  end if;
  if v_env not in ('sandbox', 'production') then
    raise exception 'That push environment isn''t valid.' using errcode = '22023';
  end if;
  -- Only words: a language tag ('fr', 'zh-Hans') and a zone name
  -- ('Africa/Nairobi'). Anything else is dropped rather than refused, so a
  -- phone with an odd setting still gets pushes, in English and UTC.
  if v_locale is not null
     and (length(v_locale) > 35 or v_locale !~ '^[A-Za-z0-9_-]+$') then
    v_locale := null;
  end if;
  if v_zone is not null
     and (length(v_zone) > 64 or v_zone !~ '^[A-Za-z0-9_/+-]+$') then
    v_zone := null;
  end if;

  if not exists (
    select 1 from public.notification_devices d
    where d.key_hash = v_hash and d.user_id = v_me
  ) then
    return;
  end if;

  -- Reinstalled, or someone else signed in on this phone: the token now
  -- belongs to this install only.
  if v_token is not null then
    update public.notification_devices d
    set apns_token = null, apns_env = null
    where d.apns_token = v_token and d.key_hash <> v_hash;
  end if;

  update public.notification_devices d
  set apns_token = v_token,
      apns_env = case when v_token is null then null else v_env end,
      locale = v_locale,
      time_zone = v_zone
  where d.key_hash = v_hash and d.user_id = v_me;
end;
$$;

-- As in 0010, and each notification now says whether it was pushed to
-- this phone (the app then doesn't show it again), and the phone's
-- collected_through moves up to the newest one returned.
create or replace function public.device_session_sync(
  p_key text,
  p_after bigint default 0
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  device public.notification_devices%rowtype;
  therapist uuid;
  news jsonb;
  newest bigint;
begin
  update public.notification_devices
  set last_seen_at = now()
  where key_hash = encode(sha256(convert_to(coalesce(p_key, ''), 'UTF8')), 'hex')
  returning * into device;
  if not found then
    return jsonb_build_object('registered', false);
  end if;

  select ta.therapist_id into therapist
    from public.therapist_accounts ta
    join auth.users u
      on lower(u.email) = ta.email and u.email_confirmed_at is not null
    where u.id = device.user_id
    limit 1;

  select
    coalesce(jsonb_agg(
      jsonb_build_object(
        'id', n.id,
        'kind', n.kind,
        'data', n.data,
        'pushed', exists (
          select 1 from public.app_notification_pushes p
          where p.notification_id = n.id and p.key_hash = device.key_hash
        ))
      order by n.id), '[]'::jsonb),
    max(n.id)
  into news, newest
  from (
    select * from public.app_notifications
    where user_id = device.user_id
      and id > coalesce(p_after, 0)
      and created_at > now() - interval '3 days'
    order by id
    limit 50
  ) n;

  if newest is not null and newest > device.collected_through then
    update public.notification_devices
    set collected_through = newest
    where key_hash = device.key_hash;
  end if;

  return jsonb_build_object(
    'registered', true,
    'notifications', news,
    'upcoming', coalesce((
      select jsonb_agg(
        public.session_notification_data(
          r, case when r.user_id = device.user_id then 'client' else 'therapist' end)
        order by r.scheduled_at)
      from public.therapy_requests r
      where r.status = 'confirmed'
        and r.scheduled_at > now() - interval '15 minutes'
        and r.scheduled_at < now() + interval '30 days'
        and (r.user_id = device.user_id
             or (therapist is not null and r.therapist_id = therapist))
    ), '[]'::jsonb),
    'active', therapist is not null or exists (
      select 1 from public.therapy_requests r
      where r.user_id = device.user_id and r.status in ('pending', 'confirmed')
    )
  );
end;
$$;

-- ── Sending ──────────────────────────────────────────────────────────

-- After a notification is queued: if its person has an iPhone with a push
-- token, ask session-push to send it. pg_net sends once this transaction
-- commits, so the function can read the row. Without the Vault secret
-- session_push_secret it does nothing. Never stops the notification itself.
create or replace function public.push_app_notification()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_secret text;
  v_url text;
begin
  if not exists (
    select 1 from public.notification_devices d
    where d.user_id = new.user_id
      and d.platform = 'ios'
      and d.apns_token is not null
  ) then
    return null;
  end if;

  select decrypted_secret into v_secret
    from vault.decrypted_secrets where name = 'session_push_secret' limit 1;
  if coalesce(v_secret, '') = '' then
    return null;
  end if;
  select decrypted_secret into v_url
    from vault.decrypted_secrets where name = 'session_push_url' limit 1;

  perform net.http_post(
    url := coalesce(
      nullif(v_url, ''),
      'https://zpcfavemnvfhqaxqhmri.supabase.co/functions/v1/session-push'),
    headers := jsonb_build_object(
      'Authorization', 'Bearer ' || v_secret,
      'Content-Type', 'application/json'),
    body := jsonb_build_object('notification_id', new.id),
    timeout_milliseconds := 10000
  );
  return null;
exception when others then
  raise warning 'session push for notification % failed: %', new.id, sqlerrm;
  return null;
end;
$$;

drop trigger if exists app_notifications_push on public.app_notifications;
create trigger app_notifications_push
  after insert on public.app_notifications
  for each row execute function public.push_app_notification();

-- What session-push needs for one notification: its facts, and the
-- iPhones still to tell, each with its token, push environment, language
-- and time zone. Not an iPhone that already collected it, nor one it was
-- pushed to already. For a reminder, not an iPhone that synced after the
-- session was booked or last moved: it scheduled the reminder itself
-- (lib/notifications/session_notifications.dart), and two would show.
-- Null for a notification that no longer exists.
create or replace function public.session_push_targets(p_notification_id bigint)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  n public.app_notifications%rowtype;
  set_at timestamptz;
begin
  select * into n from public.app_notifications where id = p_notification_id;
  if not found then
    return null;
  end if;

  if n.kind = 'session_reminder' then
    select max(b.created_at) into set_at
      from public.app_notifications b
      where b.user_id = n.user_id
        and b.kind in ('session_booked', 'session_changed')
        and b.data ->> 'request_id' = n.data ->> 'request_id'
        and b.id < n.id;
  end if;

  return jsonb_build_object(
    'id', n.id,
    'kind', n.kind,
    'data', n.data,
    'created_at', n.created_at,
    'devices', coalesce((
      select jsonb_agg(jsonb_build_object(
          'key_hash', d.key_hash,
          'token', d.apns_token,
          'env', coalesce(d.apns_env, 'production'),
          'locale', d.locale,
          'time_zone', d.time_zone)
        order by d.created_at)
      from public.notification_devices d
      where d.user_id = n.user_id
        and d.platform = 'ios'
        and d.apns_token is not null
        and d.collected_through < n.id
        and not exists (
          select 1 from public.app_notification_pushes p
          where p.notification_id = n.id and p.key_hash = d.key_hash)
        and not (n.kind = 'session_reminder'
                 and set_at is not null
                 and d.last_seen_at > set_at)
    ), '[]'::jsonb)
  );
end;
$$;

-- What session-push did with one notification: [p_sent] installs (key
-- hashes) got it; [p_dead] installs' tokens Apple says are gone (app
-- deleted, or a token for another build) and are forgotten until the app
-- hands over a new one; [p_env] {key_hash: 'sandbox'|'production'} fixes
-- an install whose token only one of Apple's environments accepted.
create or replace function public.session_push_done(
  p_notification_id bigint,
  p_sent text[],
  p_dead text[] default '{}',
  p_env jsonb default '{}'
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.app_notification_pushes (notification_id, key_hash)
  select p_notification_id, d.key_hash
  from public.notification_devices d
  where d.key_hash = any (coalesce(p_sent, '{}'))
    and exists (select 1 from public.app_notifications n where n.id = p_notification_id)
  on conflict do nothing;

  update public.notification_devices
  set apns_token = null, apns_env = null
  where key_hash = any (coalesce(p_dead, '{}'));

  update public.notification_devices d
  set apns_env = e.value
  from jsonb_each_text(case when jsonb_typeof(p_env) = 'object' then p_env else '{}'::jsonb end) e
  where d.key_hash = e.key
    and d.apns_token is not null
    and e.value in ('sandbox', 'production');
end;
$$;

-- ── Grants ───────────────────────────────────────────────────────────

revoke execute on function public.set_notification_device_push(text, text, text, text, text)
  from public, anon;
grant execute on function public.set_notification_device_push(text, text, text, text, text)
  to authenticated;

-- As in 0010: the key is the credential, so anon may call it.
grant execute on function public.device_session_sync(text, bigint) to anon, authenticated;

revoke execute on function public.push_app_notification() from public, anon, authenticated;
revoke execute on function public.session_push_targets(bigint) from public, anon, authenticated;
revoke execute on function public.session_push_done(bigint, text[], text[], jsonb)
  from public, anon, authenticated;
grant execute on function public.session_push_targets(bigint) to service_role;
grant execute on function public.session_push_done(bigint, text[], text[], jsonb) to service_role;

revoke all on public.app_notification_pushes from anon, authenticated;
