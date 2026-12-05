# Colibri (https://github.com/JustVugg/colibri), moteur qwen36 (Qwen3.5/3.6 MoE, Qwen3-Coder),
# compilé avec le backend Vulkan (VK=1). La même image sert la variante CPU (COLI_VULKAN=0)
# et la variante iGPU (COLI_VULKAN=1). Pas d'image officielle : le Dockerfile.slim du projet
# ne compile que le moteur GLM, sur CPU.
ARG DEBIAN=debian:trixie-slim

FROM ${DEBIAN} AS build
RUN apt-get update \
 && apt-get install -y --no-install-recommends build-essential make git ca-certificates python3 libvulkan-dev glslc \
 && rm -rf /var/lib/apt/lists/*
ARG COLIBRI_REF=v2.3.0
RUN git clone --depth 1 --branch "${COLIBRI_REF}" https://github.com/JustVugg/colibri.git /src
WORKDIR /src/c
# znver4 : Zen 4 du Ryzen 7 7840U (AVX-512). x86-64-v3 pour une image portable.
ARG ARCH=znver4
RUN make qwen36 VK=1 ARCH="${ARCH}" -j"$(nproc)"

FROM ${DEBIAN}
RUN apt-get update \
 && apt-get install -y --no-install-recommends python3 libgomp1 libvulkan1 mesa-vulkan-drivers \
 && rm -rf /var/lib/apt/lists/*
# Disposition « source » : coli trouve le moteur qwen36, ses shaders et tools/ à côté de lui.
COPY --from=build /src/c /opt/colibri
WORKDIR /opt/colibri
ENTRYPOINT ["python3", "/opt/colibri/coli"]
CMD ["--help"]
