%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_worker_sup
%%         Supervisor for webhook delivery worker processes
%%
%%-----------------------------------------------------------------------------

-module(hookpost_worker_sup).
-author(manukyangev).

-behavior(supervisor).

-export([start_link/0]).
-export([init/1]).

-define(SERVER, ?MODULE).

%%-----------------------------------------------------------------------------
%%  @doc    start_link
%%          Start the worker supervisor locally
%%
start_link() ->
    supervisor:start_link({local, ?SERVER}, ?MODULE, []).

%%-----------------------------------------------------------------------------
%%  @doc    init
%%          Initialize supervisor strategy and worker child specs
%%
init([]) ->
    {ok, Count} = application:get_env(hookpost, worker_count),
    SupFlags = #{strategy => one_for_one, intensity => 10, period => 10},
    ChildSpecs = [
        #{
            id => {hookpost_worker, N},
            start => {hookpost_worker, start_link, []}
        }
     || N <- lists:seq(1, Count)
    ],
    {ok, {SupFlags, ChildSpecs}}.
