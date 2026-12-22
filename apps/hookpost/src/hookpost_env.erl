-module(hookpost_env).

-export([get/1, get_integer/1]).

-spec get(string()) -> string().
get(Name) ->
    case os:getenv(Name) of
        false -> error({missing_env, Name});
        Value -> Value
    end.

-spec get_integer(string()) -> integer().
get_integer(Name) ->
    list_to_integer(?MODULE:get(Name)).
