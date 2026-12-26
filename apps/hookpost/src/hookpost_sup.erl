%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_sup
%%         Top-level application supervisor
%%
%%-----------------------------------------------------------------------------

-module(hookpost_sup).
-author(manukyangev).

-behaviour(supervisor).

-export([start_link/0]).

-export([init/1]).

-define(SERVER, ?MODULE).

%%-----------------------------------------------------------------------------
%%  @doc    start_link
%%          Start the top-level supervisor locally
%%
start_link() ->
    supervisor:start_link({local, ?SERVER}, ?MODULE, []).

%%-----------------------------------------------------------------------------
%%  @doc    init
%%          Initialize supervisor strategy and child specs
%%
init([]) ->
    SupFlags = #{
        strategy => one_for_one,
        intensity => 5,
        period => 10
    },
    ChildSpecs = [
        #{
            id => hookpost_worker_sup,
            start => {hookpost_worker_sup, start_link, []},
            type => supervisor
        }
    ],
    {ok, {SupFlags, ChildSpecs}}.
