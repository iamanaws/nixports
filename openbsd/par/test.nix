{ par }:
par.overrideAttrs (old: {
  pname = "par-pledge-check";

  postPatch = old.postPatch + ''
    substituteInPlace par.c --replace-fail 'pledge("stdio", NULL)' \
      'pledge(getenv("PAR_TEST_BAD_PROMISE") ? "invalid" : "stdio", NULL)'
    # Read a fixture after par has called pledge and before it processes input.
    substituteInPlace par.c --replace-fail 'env = getenv("PARBODY");' '
      if (getenv("PAR_TEST_OPEN")) {
        fputs("opening fixture\n", stderr);
        return fopen("fixture", "r") == NULL;
      }
      env = getenv("PARBODY");'
  '';

  postInstallCheck = ''
    status=0
    PAR_TEST_BAD_PROMISE=1 "$out/bin/par" </dev/null >error.log || status=$?
    test "$status" -eq 1
    printf 'par error:\npledge\n' | diff -u - error.log

    ulimit -c 0
    touch fixture
    status=0
    PAR_TEST_OPEN=1 "$out/bin/par" </dev/null 2>probe.log || status=$?
    grep -Fx 'opening fixture' probe.log
    if [ "$status" -ne $((128 + $(kill -l ABRT))) ]; then
      echo "expected SIGABRT from par, got exit status $status" >&2
      exit 1
    fi
  '';
})
