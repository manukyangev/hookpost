%%-----------------------------------------------------------------------------
%%
%%  @doc   hookpost_env_tests
%%         Tests for environment variable helpers
%%
%%-----------------------------------------------------------------------------

-module(hookpost_env_tests).
-author(manukyangev).

-include_lib("eunit/include/eunit.hrl").

get_existing_env_test() ->
    Name = "HOOKPOST_TEST_GET_VAR",
    os:putenv(Name, "hello"),
    try
        ?assertEqual("hello", hookpost_env:get(Name))
    after
        os:unsetenv(Name)
    end.

get_missing_env_test() ->
    Name = "HOOKPOST_TEST_MISSING_VAR",
    os:unsetenv(Name),
    ?assertError({missing_env, Name}, hookpost_env:get(Name)).

get_integer_valid_test() ->
    Name = "HOOKPOST_TEST_INT_VAR",
    os:putenv(Name, "5432"),
    try
        ?assertEqual(5432, hookpost_env:get_integer(Name))
    after
        os:unsetenv(Name)
    end.

get_integer_negative_test() ->
    Name = "HOOKPOST_TEST_NEG_INT_VAR",
    os:putenv(Name, "-42"),
    try
        ?assertEqual(-42, hookpost_env:get_integer(Name))
    after
        os:unsetenv(Name)
    end.

get_integer_invalid_test() ->
    Name = "HOOKPOST_TEST_BAD_INT_VAR",
    os:putenv(Name, "not_an_int"),
    try
        ?assertError(badarg, hookpost_env:get_integer(Name))
    after
        os:unsetenv(Name)
    end.

get_integer_missing_test() ->
    Name = "HOOKPOST_TEST_MISSING_INT_VAR",
    os:unsetenv(Name),
    ?assertError({missing_env, Name}, hookpost_env:get_integer(Name)).

get_empty_env_returns_empty_string_test() ->
    Name = "HOOKPOST_TEST_EMPTY_VAR",
    os:putenv(Name, ""),
    try
        ?assertEqual("", hookpost_env:get(Name))
    after
        os:unsetenv(Name)
    end.

get_integer_empty_string_test() ->
    Name = "HOOKPOST_TEST_EMPTY_INT_VAR",
    os:putenv(Name, ""),
    try
        ?assertError(badarg, hookpost_env:get_integer(Name))
    after
        os:unsetenv(Name)
    end.

get_integer_float_string_test() ->
    Name = "HOOKPOST_TEST_FLOAT_INT_VAR",
    os:putenv(Name, "3.14"),
    try
        ?assertError(badarg, hookpost_env:get_integer(Name))
    after
        os:unsetenv(Name)
    end.

get_integer_whitespace_test() ->
    Name = "HOOKPOST_TEST_WS_INT_VAR",
    os:putenv(Name, " 42"),
    try
        ?assertError(badarg, hookpost_env:get_integer(Name))
    after
        os:unsetenv(Name)
    end.
