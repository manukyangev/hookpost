shell:
	set -a; . ./.env; set +a; rebar3 shell --apps hookpost

test:
	set -a; . ./.env; set +a; rebar3 eunit

dialyzer:
	rebar3 dialyzer