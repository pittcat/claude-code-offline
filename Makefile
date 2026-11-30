.PHONY: check fetch build test package clean verify

check:
	builder/check-build-host.sh

fetch:
	builder/fetch-claude.sh
	builder/fetch-python-runtime.sh
	builder/prepare-wheelhouse.sh
	builder/fetch-bundled-tools.sh

verify:
	builder/verify-artifacts.sh

build:
	builder/build.sh

package:
	builder/package.sh

test:
	tests/test-builder.sh
	tests/test-config.sh
	tests/test-config-menu.sh
	tests/test-bypass-permissions.sh
	tests/test-offline.sh
	tests/test-security.sh
	tests/test-install-failures.sh
	tests/test-bundled-tools.sh
	tests/test-claude-config-loading.sh

clean:
	rm -rf build
