-module(hookpost_sup_tests).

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
        [#{id => hookpost_db, start => {hookpost_db, start_link, []}}],
        ChildSpecs
    ).

app_stop_returns_ok_test() ->
    ?assertEqual(ok, hookpost_app:stop(unused_state)).
