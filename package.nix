{ buildHelixPlugin }:
buildHelixPlugin {
  pname = "mermaid";
  version = "0.1.0-dev";
  src = builtins.path {
    name = "mermaid-source";
    path = ./.;
    filter = path: type:
      builtins.elem (builtins.substring (builtins.stringLength (toString ./.)) (-1) path) [
        "/cog.scm"
        "/mermaid.scm"
        "/mermaid"
        "/mermaid/model.scm"
        "/mermaid/providers.scm"
        "/mermaid/renderer.scm"
      ];
  };
}
