%%%-------------------------------------------------------------------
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

%% sup_flags() = #{strategy => strategy(),         % optional
%%                 intensity => non_neg_integer(), % optional
%%                 period => pos_integer()}        % optional
%% child_spec() = #{id => child_id(),       % mandatory
%%                  start => mfargs(),      % mandatory
%%                  restart => restart(),   % optional
%%                  shutdown => shutdown(), % optional
%%                  type => worker(),       % optional
%%                  modules => modules()}   % optional

%%-----------------------------------------------------------------------------
%%  @doc    init
%%          Initialize supervisor strategy and child specs
%%
init([]) ->
    SupFlags = #{
        strategy => one_for_all,
        intensity => 0,
        period => 1
    },
    ChildSpecs = [
        #{id => hookpost_db, start => {hookpost_db, start_link, []}},
        #{id => hookpost_worker, start => {hookpost_worker, start_link, []}},
        #{id => hookpost_retrier, start => {hookpost_retrier, start_link, []}}
    ],
    {ok, {SupFlags, ChildSpecs}}.

%% internal functions
