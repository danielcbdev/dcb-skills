.PHONY: test lint

test:
	sh tests/lint.sh && bats tests/unit

lint:
	shellcheck -s sh -e SC3043 $$(git ls-files '*.sh' '*/templates/common/githooks/*') && sh tests/lint.sh
