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
        #{
            strategy => one_for_all,
            intensity => 0,
            period => 1
        },
        SupFlags
    ),
    ?assertEqual(
        [
            #{id => hookpost_db, start => {hookpost_db, start_link, []}},
            #{id => hookpost_worker, start => {hookpost_worker, start_link, []}},
            #{id => hookpost_retrier, start => {hookpost_retrier, start_link, []}}
        ],
        ChildSpecs
    ).

app_stop_returns_ok_test() ->
    meck:new(cowboy, [non_strict]),
    meck:expect(cowboy, stop_listener, fun(hookpost_http) -> ok end),
    try
        ?assertEqual(ok, hookpost_app:stop(unused_state)),
        ?assert(meck:validate(cowboy))
    after
        meck:unload(cowboy)
    end.
