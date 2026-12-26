shell:
	set -a; . ./.env; set +a; rebar3 shell --apps hookpost

test:
	set -a; . ./.env; set +a; rebar3 eunit

fmt:
	rebar3 fmt

dialyzer:
	rebar3 dialyzer