{pkgs, ...}: let
  host = "127.0.0.1";
  port = "30001";
  modelDir = "/model";
in {
  services.tailscale.serve = {
    enable = true;
    services.sglang.endpoints."tcp:80" = "http://${host}:${port}";
  };

  hardware.nvidia-container-toolkit = {
    enable = true;
    # The LXC receives its GPU devices from Incus.
    suppressNvidiaDriverAssertion = true;
    device-name-strategy = "uuid";
  };

  # Docker can start while the toolkit is still generating the GPU spec.
  systemd.services.docker-sglang.after = ["nvidia-container-toolkit-cdi-generator.service"];
  virtualisation.docker.storageDriver = "overlay2";
  virtualisation.oci-containers = {
    backend = "docker";
    containers.sglang = {
      autoStart = false;
      # lmsysorg/sglang:v0.5.19, linux/amd64
      image = "lmsysorg/sglang@sha256:37bbbd3444732a464bbc68dee4fb0164e0ce9e18e2f027f3fc967f1152d3c262";
      devices = ["nvidia.com/gpu=GPU-cc73cd6d-bb35-b4ec-7829-cf1be2718f2e"];
      networks = ["host"];
      extraOptions = ["--shm-size=4g"];
      volumes = [
        "${pkgs.qwen3-8-27b-awq-int4}:${modelDir}:ro"
        "sglang-cache:/root/.cache/sglang"
      ];
      environment = {
        HF_HUB_OFFLINE = "1";
        OMP_NUM_THREADS = "4";
      };
      entrypoint = "sglang";
      cmd = [
        "serve"
        "--model-path=${modelDir}"
        "--served-model-name=Qwen3.8-27B-AWQ-INT4"
        "--host=${host}"
        "--port=${port}"
        "--sleep-on-idle"
        "--mem-fraction-static=0.92"
        "--max-running-requests=8"
        "--context-length=8192"
        "--max-total-tokens=8192"
        "--disable-radix-cache"
        "--cuda-graph-max-bs-decode=8"
        "--disable-prefill-cuda-graph"
        "--attention-backend=triton"
      ];
    };
  };
}
