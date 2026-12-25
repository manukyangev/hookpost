%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_env
%%         Environment variable access and parsing
%%
%%-----------------------------------------------------------------------------

-module(hookpost_env).
-author(manukyangev).

-export([get/1, get_integer/1]).

%%-----------------------------------------------------------------------------
%%  @doc    get
%%          Return environment variable
%%
-spec get(string()) -> string().

get(Name) ->
    case os:getenv(Name) of
        false -> error({missing_env, Name});
        Value -> Value
    end.

%%-----------------------------------------------------------------------------
%%  @doc    get_integer
%%          Return environment variable parsed as an integer
%%
-spec get_integer(string()) -> integer().

get_integer(Name) ->
    list_to_integer(?MODULE:get(Name)).
