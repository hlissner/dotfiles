# packages/fself.nix --- wrap an ELF in a fake (unsigned, unencrypted) PS3 SELF
#
# Not in nixpkgs. One small tool out of PSL1GHT, the homebrew SDK; the rest of
# it wants a PPU cross toolchain I have no use for. bin/to-iso needs it because
# RPCS3 decides whether an iso is decrypted by looking for a SELF header on
# EBOOT.BIN, so a bare ELF there reads as "encrypted, and you have no key".

{ lib, stdenv, fetchFromGitHub, zlib, ... }:

stdenv.mkDerivation {
  pname = "fself";
  version = "0-unstable-2026-11-04";

  src = fetchFromGitHub {
    owner = "ps3dev";
    repo = "PSL1GHT";
    rev = "dd4e8c9be744e3273d665c393fa6d97a87402e2e";
    hash = "sha256-E9zepSx6ZnsNfsi8fUVaPwz1T2tu9Z+1QI0S5Kp5JzM=";
  };

  sourceRoot = "source/tools/fself";
  buildInputs = [ zlib ];
  enableParallelBuilding = true;

  installPhase = "install -Dm755 fself $out/bin/fself";

  meta = {
    description = "Wraps a PS3 ELF in a fake SELF";
    homepage = "https://github.com/ps3dev/PSL1GHT";
    license = lib.licenses.mit;
    mainProgram = "fself";
  };
}
