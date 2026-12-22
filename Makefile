shell:
	set -a; . ./.env; set +a; rebar3 shell --apps hookpost
