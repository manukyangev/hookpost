%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_sup_tests
%%         Tests for application supervision
%%
%%-----------------------------------------------------------------------------

-module(hookpost_sup_tests).
-author(manukyangev).

-include_lib("eunit/include/eunit.hrl").

sup_init_returns_expected_flags_and_children_test() ->
    {ok, {SupFlags, ChildSpecs}} = hookpost_sup:init([]),
    ?assertEqual(
        #{strategy => one_for_one, intensity => 5, period => 10}, SupFlags
    ),
    ?assertEqual(
        [
            #{
                id => hookpost_worker_sup,
                start => {hookpost_worker_sup, start_link, []},
                type => supervisor
            }
        ],
        ChildSpecs
    ).

app_stop_returns_ok_test() ->
    meck:new(cowboy, [non_strict]),
    meck:expect(cowboy, stop_listener, fun(hookpost_http) -> ok end),
    meck:new(pooler, [non_strict]),
    meck:expect(pooler, rm_pool, fun(hookpost_db_pool) -> ok end),
    try
        ?assertEqual(ok, hookpost_app:stop(unused_state)),
        ?assert(meck:validate(cowboy)),
        ?assert(meck:validate(pooler))
    after
        meck:unload(cowboy),
        meck:unload(pooler)
    end.
