%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_worker_sup_tests
%%         Tests for webhook worker supervisor child configuration
%%
%%-----------------------------------------------------------------------------

-module(hookpost_worker_sup_tests).
-author(manukyangev).

-include_lib("eunit/include/eunit.hrl").

creates_configured_number_of_workers_test() ->
    _ = application:load(hookpost),
    ok = application:set_env(hookpost, worker_count, 4),
    try
        {ok, {_Flags, Children}} = hookpost_worker_sup:init([]),
        Ids = [Id || #{id := Id} <- Children],
        ?assertEqual([{hookpost_worker, N} || N <- lists:seq(1, 4)], Ids)
    after
        ok = application:unload(hookpost)
    end.
