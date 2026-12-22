# azure-mcp is a .NET native-AOT binary that dlopen()s ICU and OpenSSL at
# runtime, but the package only links libstdc++, so it aborts ("Couldn't find
# a valid ICU package", "No usable version of libssl"). Adding both to its
# RUNPATH fixes it without LD_LIBRARY_PATH leaking into the `az` it spawns.
# Remove once nixpkgs ships them with it.
final: prev: {
  azure-mcp = prev.azure-mcp.overrideAttrs (old: {
    runtimeDependencies =
      (old.runtimeDependencies or [ ])
      ++ map final.lib.getLib [
        final.icu
        final.openssl
      ];
  });
}
