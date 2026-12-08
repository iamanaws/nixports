{
  postPatch = ''
    # The port's pledge error uses the i18n flavor's wide-character buffer.
    substituteInPlace par.c --replace-fail 'wcscpy(errmsg, L"pledge' 'strcpy(errmsg, "pledge'
  '';
  installCheckPhase = ''
    runHook preInstallCheck
    printf 'one two three\n' | "$out/bin/par" w7 > actual
    printf 'one two\nthree\n' | diff -u - actual
    runHook postInstallCheck
  '';
}
