{ openbsd, perlPackages }:
perlPackages.buildPerlPackage {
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
}
