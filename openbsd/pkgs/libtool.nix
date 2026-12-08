{
  openbsd,
  perl,
  perlPackages,
  runCommand,
  makeWrapper,
  stdenv,
}:
let
  mkTemp = perlPackages.buildPerlPackage {
    pname = "OpenBSD-MkTemp";
    version = "0.02";
    src = "${openbsd.source}/gnu/usr.bin/perl/cpan/OpenBSD-MkTemp";
    preConfigure = ''
      cat > Makefile.PL <<'PERL'
      use ExtUtils::MakeMaker;
      WriteMakefile(NAME => "OpenBSD::MkTemp", VERSION_FROM => "lib/OpenBSD/MkTemp.pm");
      PERL
    '';
    doCheck = true;
  };
in
runCommand "openbsd-libtool"
  {
    nativeBuildInputs = [
      perl
      makeWrapper
    ];
    meta.mainProgram = "libtool";
  }
  ''
    mkdir -p "$out/bin" "$out/libexec" "$out/lib"
    cp -R ${openbsd.source}/usr.bin/libtool/LT "$out/lib"
    # The compiler's libc output supplies the base libraries on a managed system.
    substituteInPlace "$out/lib/LT/Mode/Link.pm" \
      --replace-fail 'my $search_dir_list = LT::UList->new;' 'my $search_dir_list = LT::UList->new(q{${stdenv.cc.libc}/lib});' \
      --replace-fail "LT::UList->new('/usr/lib')" 'LT::UList->new($ltconfig->search_dirs)'
    cp ${openbsd.source}/usr.bin/libtool/libtool "$out/libexec/"
    chmod +w "$out/libexec/libtool"
    patchShebangs "$out/libexec"
    makeWrapper "$out/libexec/libtool" "$out/bin/libtool" \
      --prefix PERL5LIB : "$out/lib:${perlPackages.makePerlPath [ mkTemp ]}"
    "$out/bin/libtool" --version
  ''
