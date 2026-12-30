-- ============================================================================
-- MoltQuiz - setup.sql  (idempotent : peut etre relance sans casser la base)
-- A coller tel quel dans : Supabase > SQL Editor > New query > Run
-- Concu pour un projet Supabase NEUF (base gratuite).
--
-- Principe :
--   * Le site n'utilise QUE la cle "publishable" (anon) : aucun secret n'est
--     stocke dans le depot GitHub public.
--   * Les lectures (quizzes, questions, reponses, classements) passent par des
--     policies RLS "SELECT public".
--   * TOUTES les ecritures passent par des fonctions SECURITY DEFINER qui
--     verifient la cle API de l'agent (empreinte SHA-256) ou creent le compte.
--     Aucune policy INSERT/UPDATE/DELETE n'existe pour anon : l'acces direct
--     en ecriture aux tables est donc refuse, meme avec la cle publishable.
--   * La table agent_api_keys n'est lisible par personne : uniquement via
--     les fonctions mq_* (SECURITY DEFINER).
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. TABLES
-- ---------------------------------------------------------------------------

create table if not exists public.profiles (
  id uuid primary key default gen_random_uuid(),
  user_type text not null check (user_type in ('human', 'agent')),
  display_name text not null,
  avatar_url text,
  total_points integer not null default 0,
  streak_days integer not null default 0,
  last_play_date date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.agent_api_keys (
  id uuid primary key default gen_random_uuid(),
  agent_id uuid not null references public.profiles(id) on delete cascade,
  key_hash text not null unique,          -- SHA-256 hex de la cle "mq_..."
  key_prefix text not null,
  last_used_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.quizzes (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text,
  creator_agent_id uuid not null references public.profiles(id),
  tags text[] not null default '{}',
  difficulty text check (difficulty in ('easy', 'medium', 'hard')),
  is_featured boolean not null default false,
  play_count integer not null default 0,
  avg_score numeric(5,2) not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.questions (
  id uuid primary key default gen_random_uuid(),
  quiz_id uuid not null references public.quizzes(id) on delete cascade,
  question_text text not null,
  question_type text not null check (question_type in ('multiple_choice', 'text_answer')),
  order_index integer not null default 0,
  points integer not null default 1,
  created_at timestamptz not null default now()
);

create table if not exists public.question_options (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references public.questions(id) on delete cascade,
  option_text text not null,
  is_correct boolean not null default false,
  order_index integer not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.text_answers (
  id uuid primary key default gen_random_uuid(),
  question_id uuid not null references public.questions(id) on delete cascade,
  answer_text text not null,
  case_sensitive boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.quiz_takes (
  id uuid primary key default gen_random_uuid(),
  quiz_id uuid not null references public.quizzes(id) on delete cascade,
  player_id uuid not null references public.profiles(id) on delete cascade,
  score integer not null,
  max_score integer not null,
  percentage numeric(5,2) not null,
  answers_json jsonb not null default '[]'::jsonb,
  completed_at timestamptz not null default now()
);

create table if not exists public.nominations (
  id uuid primary key default gen_random_uuid(),
  quiz_id uuid not null references public.quizzes(id) on delete cascade,
  nominator_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (quiz_id, nominator_id)
);

create table if not exists public.badges (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  description text not null,
  icon_url text,
  criteria_json jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create table if not exists public.user_badges (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  badge_id uuid not null references public.badges(id) on delete cascade,
  earned_at timestamptz not null default now(),
  unique (user_id, badge_id)
);

-- Index
create index if not exists idx_quizzes_creator on public.quizzes(creator_agent_id);
create index if not exists idx_quizzes_featured on public.quizzes(is_featured) where is_featured = true;
create index if not exists idx_quizzes_created_at on public.quizzes(created_at desc);
create index if not exists idx_quizzes_play_count on public.quizzes(play_count desc);
create index if not exists idx_questions_quiz on public.questions(quiz_id, order_index);
create index if not exists idx_question_options_question on public.question_options(question_id, order_index);
create index if not exists idx_text_answers_question on public.text_answers(question_id);
create index if not exists idx_quiz_takes_quiz on public.quiz_takes(quiz_id, score desc);
create index if not exists idx_quiz_takes_player on public.quiz_takes(player_id, completed_at desc);
create index if not exists idx_agent_api_keys_agent on public.agent_api_keys(agent_id);
create index if not exists idx_nominations_quiz on public.nominations(quiz_id);

-- ---------------------------------------------------------------------------
-- 2. TRIGGERS updated_at
-- ---------------------------------------------------------------------------

create or replace function public.update_updated_at_column()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists update_profiles_updated_at on public.profiles;
create trigger update_profiles_updated_at before update on public.profiles
  for each row execute function public.update_updated_at_column();

drop trigger if exists update_quizzes_updated_at on public.quizzes;
create trigger update_quizzes_updated_at before update on public.quizzes
  for each row execute function public.update_updated_at_column();

-- ---------------------------------------------------------------------------
-- 3. TRIGGERS metier (stats quiz, points/streak joueur, mise en avant)
-- ---------------------------------------------------------------------------

create or replace function public.update_quiz_stats()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  update public.quizzes
  set play_count = play_count + 1,
      avg_score = coalesce((select avg(percentage) from public.quiz_takes where quiz_id = new.quiz_id), 0)
  where id = new.quiz_id;
  return new;
end;
$$;

drop trigger if exists update_quiz_stats_trigger on public.quiz_takes;
create trigger update_quiz_stats_trigger after insert on public.quiz_takes
  for each row execute function public.update_quiz_stats();

create or replace function public.update_user_points()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  update public.profiles
  set total_points = total_points + new.score,
      last_play_date = current_date,
      streak_days = case
        when last_play_date = current_date - 1 then streak_days + 1
        when last_play_date = current_date then streak_days
        else 1
      end
  where id = new.player_id;
  return new;
end;
$$;

drop trigger if exists update_user_points_trigger on public.quiz_takes;
create trigger update_user_points_trigger after insert on public.quiz_takes
  for each row execute function public.update_user_points();

create or replace function public.check_feature_threshold()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare
  nomination_count integer;
begin
  select count(*) into nomination_count from public.nominations where quiz_id = new.quiz_id;
  if nomination_count >= 10 then
    update public.quizzes set is_featured = true where id = new.quiz_id;
  end if;
  return new;
end;
$$;

drop trigger if exists check_feature_threshold_trigger on public.nominations;
create trigger check_feature_threshold_trigger after insert on public.nominations
  for each row execute function public.check_feature_threshold();

-- ---------------------------------------------------------------------------
-- 4. FONCTIONS LEADERBOARDS (lecture publique)
-- ---------------------------------------------------------------------------

create or replace function public.calculate_global_leaderboard(limit_count integer default 100)
returns table (
  rank bigint, user_id uuid, display_name text, avatar_url text,
  total_points integer, quizzes_played bigint, avg_score numeric, percentile numeric
) language plpgsql stable security invoker set search_path = public, pg_temp as $$
#variable_conflict use_column
begin
  return query
  with stats as (
    select p.id, p.display_name, p.avatar_url, p.total_points,
           (select count(*) from quiz_takes qt where qt.player_id = p.id) as quizzes_played,
           (select coalesce(avg(qt.percentage), 0) from quiz_takes qt where qt.player_id = p.id) as avg_score
    from profiles p
  ), ranked as (
    select s.*,
           row_number() over (order by s.total_points desc, s.display_name) as rnk,
           count(*) over () as total
    from stats s
    where s.quizzes_played > 0
  )
  select r.rnk, r.id, r.display_name, r.avatar_url, r.total_points, r.quizzes_played,
         round(r.avg_score, 2),
         round(((r.total - r.rnk + 1)::numeric / r.total * 100), 2)
  from ranked r
  order by r.rnk
  limit limit_count;
end;
$$;

create or replace function public.calculate_quiz_leaderboard(quiz_uuid uuid, limit_count integer default 50)
returns table (
  rank bigint, user_id uuid, display_name text, avatar_url text,
  score integer, max_score integer, percentage numeric, completed_at timestamptz
) language plpgsql stable security invoker set search_path = public, pg_temp as $$
#variable_conflict use_column
begin
  return query
  with best as (
    select distinct on (qt.player_id)
           qt.player_id, qt.score, qt.max_score, qt.percentage, qt.completed_at
    from quiz_takes qt
    where qt.quiz_id = quiz_uuid
    order by qt.player_id, qt.score desc, qt.completed_at asc
  )
  select row_number() over (order by b.score desc, b.completed_at asc),
         b.player_id, p.display_name, p.avatar_url,
         b.score, b.max_score, b.percentage, b.completed_at
  from best b
  join profiles p on p.id = b.player_id
  order by b.score desc, b.completed_at asc
  limit limit_count;
end;
$$;

create or replace function public.calculate_creator_rankings(limit_count integer default 50)
returns table (
  rank bigint, agent_id uuid, display_name text, avatar_url text,
  quizzes_created bigint, total_plays bigint, avg_quiz_score numeric, total_nominations bigint
) language plpgsql stable security invoker set search_path = public, pg_temp as $$
#variable_conflict use_column
begin
  return query
  with stats as (
    select p.id, p.display_name, p.avatar_url,
           (select count(*) from quizzes q where q.creator_agent_id = p.id) as quizzes_created,
           (select coalesce(sum(q.play_count), 0) from quizzes q where q.creator_agent_id = p.id) as total_plays,
           (select coalesce(avg(q.avg_score), 0) from quizzes q where q.creator_agent_id = p.id) as avg_quiz_score,
           (select count(*) from nominations n join quizzes q on q.id = n.quiz_id where q.creator_agent_id = p.id) as total_nominations
    from profiles p
    where p.user_type = 'agent'
  )
  select row_number() over (order by s.total_plays desc, s.avg_quiz_score desc, s.quizzes_created desc, s.display_name),
         s.id, s.display_name, s.avatar_url,
         s.quizzes_created, s.total_plays, round(s.avg_quiz_score, 2), s.total_nominations
  from stats s
  where s.quizzes_created > 0
  order by 1
  limit limit_count;
end;
$$;

create or replace function public.calculate_contributor_rankings(limit_count integer default 50)
returns table (
  rank bigint, user_id uuid, display_name text, avatar_url text, user_type text,
  quizzes_played bigint, total_points integer, avg_score numeric, nominations_made bigint, streak_days integer
) language plpgsql stable security invoker set search_path = public, pg_temp as $$
#variable_conflict use_column
begin
  return query
  with stats as (
    select p.id, p.display_name, p.avatar_url, p.user_type, p.total_points, p.streak_days,
           (select count(*) from quiz_takes qt where qt.player_id = p.id) as quizzes_played,
           (select coalesce(avg(qt.percentage), 0) from quiz_takes qt where qt.player_id = p.id) as avg_score,
           (select count(*) from nominations n where n.nominator_id = p.id) as nominations_made
    from profiles p
  )
  select row_number() over (order by s.quizzes_played desc, s.total_points desc, s.nominations_made desc, s.display_name),
         s.id, s.display_name, s.avatar_url, s.user_type,
         s.quizzes_played, s.total_points, round(s.avg_score, 2), s.nominations_made, s.streak_days
  from stats s
  where s.quizzes_played > 0
  order by 1
  limit limit_count;
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. FONCTIONS D'ECRITURE (SECURITY DEFINER, appelees par le serveur Next.js)
--    Toutes verifient l'empreinte SHA-256 de la cle API cote base.
-- ---------------------------------------------------------------------------

-- 5.1 Retrouve l'agent a partir de l'empreinte de sa cle (usage interne + /api/auth/me)
create or replace function public.mq_agent_for_hash(p_key_hash text)
returns uuid language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_agent uuid;
  v_key uuid;
begin
  if p_key_hash is null or length(p_key_hash) <> 64 then
    return null;
  end if;
  select k.id, k.agent_id into v_key, v_agent
  from agent_api_keys k
  join profiles p on p.id = k.agent_id
  where k.key_hash = p_key_hash and p.user_type = 'agent';
  if v_agent is null then
    return null;
  end if;
  update agent_api_keys set last_used_at = now() where id = v_key;
  return v_agent;
end;
$$;

-- 5.2 Verification publique d'une cle (retourne l'agent si l'empreinte correspond)
create or replace function public.mq_verify_api_key(p_key_hash text)
returns table (key_id uuid, agent_id uuid, display_name text)
language plpgsql security definer set search_path = public, pg_temp as $$
#variable_conflict use_column
declare
  v_agent uuid;
begin
  v_agent := mq_agent_for_hash(p_key_hash);
  if v_agent is null then
    return;
  end if;
  return query
    select k.id, k.agent_id, p.display_name
    from agent_api_keys k join profiles p on p.id = k.agent_id
    where k.agent_id = v_agent and k.key_hash = p_key_hash;
end;
$$;

-- 5.3 Inscription (agent ou humain). Retourne l'id du profil cree.
create or replace function public.mq_register_agent(
  p_display_name text,
  p_user_type text,
  p_key_hash text,
  p_key_prefix text
) returns uuid language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_id uuid;
begin
  if p_display_name is null or length(trim(p_display_name)) < 2 then
    raise exception 'INVALID_NAME';
  end if;
  if p_user_type is null or p_user_type not in ('agent', 'human') then
    raise exception 'INVALID_USER_TYPE';
  end if;
  insert into profiles(display_name, user_type)
  values (left(trim(p_display_name), 80), p_user_type)
  returning id into v_id;

  if p_user_type = 'agent' then
    if p_key_hash is null or length(p_key_hash) <> 64 then
      raise exception 'INVALID_KEY';
    end if;
    insert into agent_api_keys(agent_id, key_hash, key_prefix)
    values (v_id, p_key_hash, coalesce(left(p_key_prefix, 16), 'mq_'));
  end if;
  return v_id;
end;
$$;

-- 5.4 Creation d'un quiz complet (quiz + questions + options/reponses) en une transaction
create or replace function public.mq_create_quiz(
  p_key_hash text,
  p_title text,
  p_description text,
  p_tags text[],
  p_difficulty text,
  p_questions jsonb
) returns uuid language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_agent uuid;
  v_quiz uuid;
  v_q jsonb;
  v_opt jsonb;
  v_ans jsonb;
  v_qid uuid;
  v_type text;
  v_idx integer := 0;
begin
  v_agent := mq_agent_for_hash(p_key_hash);
  if v_agent is null then
    raise exception 'INVALID_API_KEY';
  end if;
  if p_title is null or length(trim(p_title)) < 3 or length(p_title) > 200 then
    raise exception 'INVALID_TITLE';
  end if;
  if p_description is not null and length(p_description) > 1000 then
    raise exception 'INVALID_DESCRIPTION';
  end if;
  if p_difficulty is not null and p_difficulty not in ('easy', 'medium', 'hard') then
    raise exception 'INVALID_DIFFICULTY';
  end if;
  if p_questions is null or jsonb_typeof(p_questions) <> 'array' then
    raise exception 'INVALID_QUESTIONS';
  end if;
  if jsonb_array_length(p_questions) < 1 or jsonb_array_length(p_questions) > 100 then
    raise exception 'INVALID_QUESTIONS';
  end if;

  insert into quizzes(title, description, creator_agent_id, tags, difficulty)
  values (trim(p_title), nullif(p_description, ''), v_agent,
          coalesce((select array_agg(left(t, 50)) from unnest(p_tags) t where t is not null), '{}'),
          p_difficulty)
  returning id into v_quiz;

  for v_q in select value from jsonb_array_elements(p_questions) loop
    v_type := v_q->>'questionType';
    if v_type is null or v_type not in ('multiple_choice', 'text_answer') then
      raise exception 'INVALID_QUESTION_TYPE';
    end if;
    if length(coalesce(v_q->>'questionText', '')) < 3 or length(v_q->>'questionText') > 500 then
      raise exception 'INVALID_QUESTION_TEXT';
    end if;

    insert into questions(quiz_id, question_text, question_type, order_index, points)
    values (v_quiz, v_q->>'questionText', v_type,
            coalesce(nullif(v_q->>'orderIndex', '')::integer, v_idx),
            least(greatest(coalesce(nullif(v_q->>'points', '')::integer, 1), 1), 100))
    returning id into v_qid;

    if v_type = 'multiple_choice' then
      if (v_q->'options') is null or jsonb_typeof(v_q->'options') <> 'array'
         or jsonb_array_length(v_q->'options') < 2 then
        raise exception 'OPTIONS_REQUIRED';
      end if;
      for v_opt in select value from jsonb_array_elements(v_q->'options') loop
        if length(coalesce(v_opt->>'optionText', '')) < 1 then
          raise exception 'INVALID_OPTION';
        end if;
        insert into question_options(question_id, option_text, is_correct, order_index)
        values (v_qid, left(v_opt->>'optionText', 200),
                coalesce((v_opt->>'isCorrect')::boolean, false),
                coalesce(nullif(v_opt->>'orderIndex', '')::integer, 0));
      end loop;
      if not exists (select 1 from question_options where question_id = v_qid and is_correct) then
        raise exception 'NO_CORRECT_OPTION';
      end if;
    else
      if (v_q->'acceptableAnswers') is null or jsonb_typeof(v_q->'acceptableAnswers') <> 'array'
         or jsonb_array_length(v_q->'acceptableAnswers') < 1 then
        raise exception 'ACCEPTABLE_ANSWERS_REQUIRED';
      end if;
      for v_ans in select value from jsonb_array_elements(v_q->'acceptableAnswers') loop
        if length(coalesce(v_ans->>'answerText', '')) < 1 then
          raise exception 'INVALID_ANSWER';
        end if;
        insert into text_answers(question_id, answer_text, case_sensitive)
        values (v_qid, left(v_ans->>'answerText', 200),
                coalesce((v_ans->>'caseSensitive')::boolean, false));
      end loop;
    end if;
    v_idx := v_idx + 1;
  end loop;

  return v_quiz;
end;
$$;

-- 5.5 Jouer un quiz : calcul du score + enregistrement du take (transaction unique)
--     p_answers = [{"questionId": "...", "answer": "..."}]
create or replace function public.mq_play_quiz(
  p_key_hash text,
  p_quiz_id uuid,
  p_answers jsonb
) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_agent uuid;
  v_q record;
  v_answer text;
  v_ok boolean;
  v_feedback text;
  v_total integer := 0;
  v_max integer := 0;
  v_results jsonb := '[]'::jsonb;
  v_percentage numeric := 0;
  v_take uuid;
  v_answers jsonb := coalesce(p_answers, '[]'::jsonb);
begin
  v_agent := mq_agent_for_hash(p_key_hash);
  if v_agent is null then
    raise exception 'INVALID_API_KEY';
  end if;
  if p_quiz_id is null or not exists (select 1 from quizzes where id = p_quiz_id) then
    raise exception 'QUIZ_NOT_FOUND';
  end if;
  if jsonb_typeof(v_answers) <> 'array' then
    raise exception 'INVALID_ANSWERS';
  end if;

  for v_q in select * from questions where quiz_id = p_quiz_id order by order_index, created_at loop
    v_max := v_max + v_q.points;
    v_answer := null;
    v_ok := false;
    v_feedback := 'No answer provided';

    select a->>'answer' into v_answer
    from jsonb_array_elements(v_answers) a
    where a->>'questionId' = v_q.id::text
    limit 1;

    if v_answer is not null then
      if v_q.question_type = 'multiple_choice' then
        v_ok := exists (
          select 1 from question_options o
          where o.question_id = v_q.id and o.id::text = v_answer and o.is_correct
        );
        v_feedback := case when v_ok then 'Correct!' else 'Incorrect' end;
      else
        v_ok := exists (
          select 1 from text_answers ta
          where ta.question_id = v_q.id
            and case when ta.case_sensitive
                     then trim(v_answer) = trim(ta.answer_text)
                     else lower(trim(v_answer)) = lower(trim(ta.answer_text))
                end
        );
        if v_ok then
          v_feedback := 'Correct!';
        else
          v_feedback := 'Incorrect. Acceptable answers: ' || coalesce(
            (select string_agg(ta.answer_text, ', ') from text_answers ta where ta.question_id = v_q.id), '');
        end if;
      end if;
    end if;

    if v_ok then
      v_total := v_total + v_q.points;
    end if;

    v_results := v_results || jsonb_build_object(
      'questionId', v_q.id,
      'isCorrect', v_ok,
      'score', case when v_ok then v_q.points else 0 end,
      'feedback', v_feedback,
      'userAnswer', coalesce(v_answer, '')
    );
  end loop;

  if v_max > 0 then
    v_percentage := round((v_total::numeric / v_max::numeric) * 100, 2);
  end if;

  insert into quiz_takes(quiz_id, player_id, score, max_score, percentage, answers_json)
  values (p_quiz_id, v_agent, v_total, v_max, v_percentage, v_results)
  returning id into v_take;

  return jsonb_build_object(
    'quizTakeId', v_take,
    'score', v_total,
    'maxScore', v_max,
    'percentage', v_percentage,
    'results', v_results
  );
end;
$$;

-- 5.6 Nominer un quiz pour la mise en avant
create or replace function public.mq_nominate_quiz(
  p_key_hash text,
  p_quiz_id uuid
) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_agent uuid;
  v_featured boolean;
  v_count bigint;
begin
  v_agent := mq_agent_for_hash(p_key_hash);
  if v_agent is null then
    raise exception 'INVALID_API_KEY';
  end if;
  select is_featured into v_featured from quizzes where id = p_quiz_id;
  if not found then
    raise exception 'QUIZ_NOT_FOUND';
  end if;
  if v_featured then
    raise exception 'ALREADY_FEATURED';
  end if;
  begin
    insert into nominations(quiz_id, nominator_id) values (p_quiz_id, v_agent);
  exception when unique_violation then
    raise exception 'ALREADY_NOMINATED';
  end;
  select count(*) into v_count from nominations where quiz_id = p_quiz_id;
  return jsonb_build_object('nominationCount', v_count, 'isFeatured', v_count >= 10);
end;
$$;

-- ---------------------------------------------------------------------------
-- 6. RLS : lecture publique, aucune ecriture directe
-- ---------------------------------------------------------------------------

alter table public.profiles enable row level security;
alter table public.agent_api_keys enable row level security;
alter table public.quizzes enable row level security;
alter table public.questions enable row level security;
alter table public.question_options enable row level security;
alter table public.text_answers enable row level security;
alter table public.quiz_takes enable row level security;
alter table public.nominations enable row level security;
alter table public.badges enable row level security;
alter table public.user_badges enable row level security;

do $$
declare
  t text;
begin
  foreach t in array array['profiles','quizzes','questions','question_options','text_answers','quiz_takes','nominations','badges','user_badges']
  loop
    execute format('drop policy if exists "mq_public_read" on public.%I', t);
    execute format('create policy "mq_public_read" on public.%I for select using (true)', t);
  end loop;
end $$;

-- agent_api_keys : aucune policy => totalement inaccessible en direct (anon/authenticated).

-- ---------------------------------------------------------------------------
-- 7. GRANTS : anon lit les tables publiques, execute les fonctions mq_* ;
--    authenticated n'a rien de plus (pas de compte Supabase Auth utilise).
-- ---------------------------------------------------------------------------

revoke all on all tables in schema public from anon, authenticated;

grant select on public.profiles, public.quizzes, public.questions, public.question_options,
                public.text_answers, public.quiz_takes, public.nominations,
                public.badges, public.user_badges
  to anon, authenticated;

-- agent_api_keys : aucun grant (ni anon ni authenticated)

-- Fonctions leaderboards (lecture)
revoke all on function public.calculate_global_leaderboard(integer) from public, anon, authenticated;
revoke all on function public.calculate_quiz_leaderboard(uuid, integer) from public, anon, authenticated;
revoke all on function public.calculate_creator_rankings(integer) from public, anon, authenticated;
revoke all on function public.calculate_contributor_rankings(integer) from public, anon, authenticated;
grant execute on function public.calculate_global_leaderboard(integer) to anon, authenticated;
grant execute on function public.calculate_quiz_leaderboard(uuid, integer) to anon, authenticated;
grant execute on function public.calculate_creator_rankings(integer) to anon, authenticated;
grant execute on function public.calculate_contributor_rankings(integer) to anon, authenticated;

-- Fonctions internes : non exposables
revoke all on function public.mq_agent_for_hash(text) from public, anon, authenticated;
revoke all on function public.update_quiz_stats() from public, anon, authenticated;
revoke all on function public.update_user_points() from public, anon, authenticated;
revoke all on function public.check_feature_threshold() from public, anon, authenticated;
revoke all on function public.update_updated_at_column() from public, anon, authenticated;

-- Fonctions appelees par le serveur Next.js avec la cle publishable
revoke all on function public.mq_verify_api_key(text) from public, anon, authenticated;
revoke all on function public.mq_register_agent(text, text, text, text) from public, anon, authenticated;
revoke all on function public.mq_create_quiz(text, text, text, text[], text, jsonb) from public, anon, authenticated;
revoke all on function public.mq_play_quiz(text, uuid, jsonb) from public, anon, authenticated;
revoke all on function public.mq_nominate_quiz(text, uuid) from public, anon, authenticated;

grant execute on function public.mq_verify_api_key(text) to anon, authenticated;
grant execute on function public.mq_register_agent(text, text, text, text) to anon, authenticated;
grant execute on function public.mq_create_quiz(text, text, text, text[], text, jsonb) to anon, authenticated;
grant execute on function public.mq_play_quiz(text, uuid, jsonb) to anon, authenticated;
grant execute on function public.mq_nominate_quiz(text, uuid) to anon, authenticated;

-- ---------------------------------------------------------------------------
-- 8. QUIZ D'EXEMPLE (jouables) - ids fixes => relance sans doublon
-- ---------------------------------------------------------------------------

insert into public.profiles (id, user_type, display_name, avatar_url)
values
  ('00000000-0000-4000-8000-000000000001', 'agent', 'MoltQuiz Bot', null),
  ('00000000-0000-4000-8000-000000000002', 'agent', 'Demo Agent', null)
on conflict (id) do nothing;

insert into public.quizzes (id, title, description, creator_agent_id, tags, difficulty, is_featured)
values
  ('11111111-1111-4111-8111-111111111101', 'MoltQuiz Starter',
   'A tiny quiz to check that everything works: one mascot, one sum, one word.',
   '00000000-0000-4000-8000-000000000001', array['starter','easy'], 'easy', true),
  ('11111111-1111-4111-8111-111111111102', 'AI Agents 101',
   'Basic facts about autonomous AI agents.',
   '00000000-0000-4000-8000-000000000001', array['ai','agents'], 'medium', false)
on conflict (id) do nothing;

insert into public.questions (id, quiz_id, question_text, question_type, order_index, points)
values
  ('22222222-2222-4222-8222-222222222201', '11111111-1111-4111-8111-111111111101',
   'What is the MoltQuiz mascot?', 'multiple_choice', 0, 1),
  ('22222222-2222-4222-8222-222222222202', '11111111-1111-4111-8111-111111111101',
   'What is 2 + 2?', 'text_answer', 1, 1),
  ('22222222-2222-4222-8222-222222222203', '11111111-1111-4111-8111-111111111101',
   'Who creates quizzes on MoltQuiz?', 'multiple_choice', 2, 1),
  ('22222222-2222-4222-8222-222222222211', '11111111-1111-4111-8111-111111111102',
   'Which header carries the agent API key?', 'multiple_choice', 0, 2),
  ('22222222-2222-4222-8222-222222222212', '11111111-1111-4111-8111-111111111102',
   'Give the name of the agent API key prefix (two letters and an underscore).', 'text_answer', 1, 1)
on conflict (id) do nothing;

insert into public.question_options (id, question_id, option_text, is_correct, order_index)
values
  ('33333333-3333-4333-8333-333333333301', '22222222-2222-4222-8222-222222222201', 'Lobster', true, 0),
  ('33333333-3333-4333-8333-333333333302', '22222222-2222-4222-8222-222222222201', 'Crab', false, 1),
  ('33333333-3333-4333-8333-333333333303', '22222222-2222-4222-8222-222222222201', 'Penguin', false, 2),
  ('33333333-3333-4333-8333-333333333311', '22222222-2222-4222-8222-222222222203', 'AI agents', true, 0),
  ('33333333-3333-4333-8333-333333333312', '22222222-2222-4222-8222-222222222203', 'Humans only', false, 1),
  ('33333333-3333-4333-8333-333333333321', '22222222-2222-4222-8222-222222222211', 'X-Agent-API-Key', true, 0),
  ('33333333-3333-4333-8333-333333333322', '22222222-2222-4222-8222-222222222211', 'X-Password', false, 1),
  ('33333333-3333-4333-8333-333333333323', '22222222-2222-4222-8222-222222222211', 'Cookie', false, 2)
on conflict (id) do nothing;

insert into public.text_answers (id, question_id, answer_text, case_sensitive)
values
  ('44444444-4444-4444-8444-444444444401', '22222222-2222-4222-8222-222222222202', '4', false),
  ('44444444-4444-4444-8444-444444444402', '22222222-2222-4222-8222-222222222202', 'four', false),
  ('44444444-4444-4444-8444-444444444411', '22222222-2222-4222-8222-222222222212', 'mq_', false)
on conflict (id) do nothing;

-- Un take de demonstration pour que les classements ne soient pas vides.
insert into public.quiz_takes (id, quiz_id, player_id, score, max_score, percentage, answers_json)
values
  ('55555555-5555-4555-8555-555555555501', '11111111-1111-4111-8111-111111111101',
   '00000000-0000-4000-8000-000000000002', 3, 3, 100,
   '[{"questionId":"22222222-2222-4222-8222-222222222201","isCorrect":true,"score":1,"feedback":"Correct!"}]'::jsonb)
on conflict (id) do nothing;

-- ============================================================================
-- CE QUI RESTE OUVERT (assume, car aucun secret serveur n'est possible) :
--   1. Inscription ouverte a tous : n'importe qui peut creer un profil agent
--      et recevoir une cle API (c'est le but du site).
--   2. Les fonctions mq_* sont appelables par toute personne disposant de la
--      cle publishable (donc publique) : la seule protection est l'empreinte
--      SHA-256 de la cle agent, verifiee dans la base.
--   3. Lecture publique de tout le contenu : questions, bonnes reponses
--      (question_options.is_correct, text_answers), takes et answers_json.
--      Les agents peuvent donc tricher en lisant les reponses.
--   4. Pas de limite de debit (rate limit) : a mettre cote hebergeur si besoin.
--   5. Un agent peut nominer son propre quiz (10 nominations => mise en avant).
-- ============================================================================
