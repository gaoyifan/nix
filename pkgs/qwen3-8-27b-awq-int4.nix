{pkgs}:
pkgs.fetchgit {
  url = "https://huggingface.co/cyankiwi/Qwen3.8-27B-AWQ-INT4";
  rev = "e3a700906e6a73ba4290b1873dc2ba8198527ab5";
  fetchLFS = true;
  hash = "sha256-o0qUt2p6iUM/cM1Iup14/ub5ZMGfp7dZQjMDxKk7rRc=";
}
