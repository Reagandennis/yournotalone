-- Win-back email subject without a name to put in it.
--
-- 0039's ten-day email went out as "Your space is still here, there" to
-- anyone whose account has no name: the "there" meant for "Hi there" ended
-- up in the subject. Now the subject is "Your space is still here" when
-- there's no name, and "Your space is still here, Alex" when there is; the
-- greeting inside still says "Hi there".
--
-- Only the subject changes: the function is otherwise 0039's, which is what
-- production runs (checked against pg_get_functiondef on 2026-12-25).

create or replace function public.send_engagement_emails(p_limit int default 100)
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  care_team constant text := 'reagan.e.owiti@gmail.com';
  unsubscribe_base constant text :=
    'https://zpcfavemnvfhqaxqhmri.supabase.co/functions/v1/email-preferences?t=';
  strong constant text := '<strong style="font-weight:600;color:#191919;">';
  api_key text;
  sender text;
  r record;
  token uuid;
  link text;
  first_name text;
  -- The name itself, or null: the greeting can say "Hi there", but a
  -- subject ending ", there" reads like a mail merge gone wrong.
  known_name text;
  total_days int;
  subject text;
  headline text;
  intro text;
  box text;
  plain text;
  batch jsonb := '[]'::jsonb;
  keys text := '';
  sent int := 0;
begin
  select decrypted_secret into api_key
    from vault.decrypted_secrets where name = 'resend_api_key';
  if api_key is null then
    return 0;
  end if;
  select decrypted_secret into sender
    from vault.decrypted_secrets where name = 'resend_from';
  sender := coalesce(nullif(trim(sender), ''), 'Den eisai monos <onboarding@resend.dev>');

  for r in
    with people as (
      select u.id, u.email::text as email,
             (select max(a.day) from public.engagement_active_days(u.id) a) as last_active
        from auth.users u
       where u.email is not null
         and u.email_confirmed_at is not null
         and u.deleted_at is null
         and coalesce(u.is_anonymous, false) = false
         -- Apple's Hide My Email relays only accept mail from a domain
         -- registered with Apple. Until the Resend domain is (see the Sign in
         -- with Apple notes), these would bounce and hurt the sender's
         -- reputation. Remove this line once it is.
         and u.email not ilike '%@privaterelay.appleid.com'
         and u.created_at < now() - interval '3 days'
         and not public.engagement_holdout(u.id)
         and not exists (
           select 1 from public.email_preferences p
            where p.user_id = u.id and not p.engagement)
         -- Therapists and the care team use the app for work.
         and not exists (
           select 1 from public.therapist_accounts t where t.email = lower(u.email))
         and not exists (
           select 1 from public.admins a where a.email = lower(u.email))
         -- Never two of these emails in a week.
         and not exists (
           select 1 from public.engagement_emails e
            where e.user_id = u.id and e.sent_at > now() - interval '7 days')
    )
    select p.id, p.email, p.last_active,
           case
             when (now() at time zone 'utc')::date - p.last_active between 30 and 33 then 'away_30'
             else 'away_10'
           end as kind
      from people p
     where p.last_active is not null
       and (
         (now() at time zone 'utc')::date - p.last_active between 10 and 13
         or (now() at time zone 'utc')::date - p.last_active between 30 and 33
       )
     order by p.last_active
     limit greatest(1, least(coalesce(p_limit, 100), 100))
  loop
    insert into public.engagement_emails (user_id, kind, away_since)
    values (r.id, r.kind, r.last_active)
    on conflict do nothing;
    if not found then
      continue;
    end if;

    insert into public.email_preferences (user_id) values (r.id)
    on conflict (user_id) do nothing;
    select p.unsubscribe_token into token
      from public.email_preferences p where p.user_id = r.id;
    link := unsubscribe_base || token::text;
    known_name := public.therapy_client_first_name(r.id);
    first_name := coalesce(known_name, 'there');
    select count(*) into total_days from public.engagement_active_days(r.id);

    if r.kind = 'away_10' then
      subject := 'Your space is still here' || coalesce(', ' || known_name, '');
      headline := 'We kept your place';
      intro := 'Hi ' || public.email_escape(first_name) || ', it’s been a '
        || 'little while. There’s nothing to catch up on: everything you '
        || 'saved is right where you left it.';
      box := public.email_box('#F3F6FC', 'Three minutes, if you have them',
        '<div style="font-size:12.5px;line-height:1.55;color:#6E6E73;">'
        || 'Open the app for a breathing exercise or a ten-second check-in. '
        || 'You’ve shown up for yourself on ' || strong || total_days
        || case when total_days = 1 then ' day' else ' days' end
        || '</strong> so far, and one small step still counts.<br><br>'
        || 'If things are hard right now, the app’s ' || strong
        || 'Support</strong> page has people you can talk to today, wherever '
        || 'you are.</div>');
      plain := 'Hi ' || first_name || ','
        || E'\n\n' || 'It’s been a little while. There’s nothing to catch up '
        || 'on: everything you saved is right where you left it.'
        || E'\n\n' || 'Open the app for a breathing exercise or a ten-second '
        || 'check-in. You’ve shown up for yourself on ' || total_days
        || case when total_days = 1 then ' day' else ' days' end
        || ' so far, and one small step still counts.'
        || E'\n\n' || 'If things are hard right now, the app’s Support page '
        || 'has people you can talk to today, wherever you are.';
    else
      subject := 'One last note from us';
      headline := 'Whenever you’re ready';
      intro := 'Hi ' || public.email_escape(first_name) || ', this is the '
        || 'last email we’ll send about being away. Your journal, check-ins '
        || 'and progress stay safe in your account for whenever you want them.';
      box := public.email_box('#F6F6F6', 'If now isn’t the time',
        '<div style="font-size:12.5px;line-height:1.55;color:#6E6E73;">'
        || 'That’s okay. If something about the app didn’t work for you, '
        || strong || 'reply to this email</strong>: it reaches a person, and '
        || 'it changes what we build.<br><br>'
        || 'If things are hard, the app’s ' || strong || 'Support</strong> '
        || 'page has people you can talk to today.</div>');
      plain := 'Hi ' || first_name || ','
        || E'\n\n' || 'This is the last email we’ll send about being away. '
        || 'Your journal, check-ins and progress stay safe in your account '
        || 'for whenever you want them.'
        || E'\n\n' || 'If something about the app didn’t work for you, reply '
        || 'to this email: it reaches a person.'
        || E'\n\n' || 'If things are hard, the app’s Support page has people '
        || 'you can talk to today.';
    end if;

    plain := plain || E'\n\n' || '— Δεν είσαι μόνος'
      || E'\n\n' || 'Stop these emails: ' || link
      || E'\n' || 'Or in the app: Settings → Reminders.';

    batch := batch || jsonb_build_array(jsonb_build_object(
      'from', sender,
      'to', jsonb_build_array(r.email),
      'reply_to', care_team,
      'subject', subject,
      'html', public.email_layout(
        public.email_escape(subject),
        headline,
        intro,
        box,
        'You’re getting this because you have an account with Δεν είσαι '
          || 'μόνος, and haven’t opened the app in a while. '
          || '<a href="' || link || '">Stop these emails</a> (one tap, no '
          || 'sign-in), or turn them off in the app under Settings → '
          || 'Reminders.'
      ),
      'text', plain,
      -- RFC 8058 one-click unsubscribe, which Gmail and Yahoo require of
      -- bulk senders and show as an "Unsubscribe" link by the sender.
      'headers', jsonb_build_object(
        'List-Unsubscribe', '<' || link || '>',
        'List-Unsubscribe-Post', 'List-Unsubscribe=One-Click'
      ),
      'tags', jsonb_build_array(jsonb_build_object('name', 'kind', 'value', r.kind))
    ));
    keys := keys || r.id::text || r.kind || r.last_active::text;
    sent := sent + 1;
  end loop;

  if sent = 0 then
    return 0;
  end if;
  begin
    perform net.http_post(
      url := 'https://api.resend.com/emails/batch',
      headers := jsonb_build_object(
        'Authorization', 'Bearer ' || api_key,
        'Content-Type', 'application/json',
        'Idempotency-Key', 'engagement/' || md5(keys)
      ),
      body := batch,
      timeout_milliseconds := 20000
    );
  exception when others then
    raise warning 'engagement emails failed: %', sqlerrm;
  end;
  return sent;
end;
$$;

revoke all on function public.send_engagement_emails(int) from public, anon, authenticated;
grant execute on function public.send_engagement_emails(int) to service_role;
