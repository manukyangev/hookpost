%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_claim_tests
%%         Tests for atomic event claiming, lease expiry, and retry limits
%%
%%-----------------------------------------------------------------------------

-module(hookpost_claim_tests).
-author(manukyangev).

-include_lib("eunit/include/eunit.hrl").

claim_one() ->
    case hookpost_db:claim_batch(1) of
        {ok, [Event]} -> {ok, Event};
        {ok, []} -> none
    end.

claim_test_() ->
    {foreach, fun start/0, fun stop/1, [
        fun claims_once/0,
        fun skips_not_due/0,
        fun reclaims_expired_lease/0,
        fun concurrent_claims_are_unique/0,
        fun failure_then_dead/0,
        fun finished_are_never_claimed/0,
        fun claims_in_batches/0
    ]}.

start() ->
    {ok, _} = application:ensure_all_started(hookpost),
    ok = supervisor:terminate_child(hookpost_sup, hookpost_worker_sup),
    sql("TRUNCATE events").

stop(_) ->
    ok = application:stop(hookpost),
    ok = application:unload(hookpost).

claims_once() ->
    Id = insert(),
    ?assertMatch({ok, #{id := Id, attempts := 1}}, claim_one()),
    ?assertEqual(none, claim_one()).

skips_not_due() ->
    _ = insert(),
    _ = sql("UPDATE events SET next_attempt_at = now() + interval '1 hour'"),
    ?assertEqual(none, claim_one()).

reclaims_expired_lease() ->
    Id = insert(),
    {ok, _} = claim_one(),
    _ = sql("UPDATE events SET next_attempt_at = now() - interval '1 second'"),
    ?assertMatch({ok, #{id := Id, attempts := 2}}, claim_one()).

concurrent_claims_are_unique() ->
    Inserted = [insert() || _ <- lists:seq(1, 10)],
    Parent = self(),
    _ = [
        spawn_link(fun() -> Parent ! {claimed, claim_one()} end)
     || _ <- Inserted
    ],
    Claimed = [
        receive
            {claimed, {ok, #{id := Id}}} -> Id
        after 5000 -> error(timeout)
        end
     || _ <- Inserted
    ],
    ?assertEqual(lists:sort(Inserted), lists:sort(Claimed)).

insert() ->
    {ok, Id} = hookpost_db:insert_event(<<"http://localhost:1/x">>, <<"{}">>),
    Id.

sql(Query) ->
    hookpost_db_pool:with_conn(fun(Conn) -> epgsql:squery(Conn, Query) end).

failure_then_dead() ->
    Id = insert(),
    {ok, #{attempts := A}} = claim_one(),
    ?assertEqual({error, stale}, hookpost_db:record_failure(Id, A + 1, 5)),
    ?assertEqual(ok, hookpost_db:record_failure(Id, A, 1)),
    ?assertMatch({ok, #{status := <<"dead">>}}, hookpost_db:get_event(Id)).

finished_are_never_claimed() ->
    _ = insert(),
    _ = insert(),
    {ok, #{id := First, attempts := A1}} = claim_one(),
    ok = hookpost_db:mark_delivered(First, A1),
    {ok, #{id := Second, attempts := A2}} = claim_one(),
    ok = hookpost_db:record_failure(Second, A2, 1),
    _ = sql("UPDATE events SET next_attempt_at = now() - interval '1 hour'"),
    ?assertEqual(none, claim_one()).

claims_in_batches() ->
    _ = [insert() || _ <- lists:seq(1, 7)],
    {ok, First} = hookpost_db:claim_batch(5),
    {ok, Second} = hookpost_db:claim_batch(5),
    ?assertEqual({5, 2}, {length(First), length(Second)}),
    ?assertEqual({ok, []}, hookpost_db:claim_batch(5)).
