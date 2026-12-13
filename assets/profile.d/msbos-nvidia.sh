# msbos — NVIDIA: força o vendor GLX da NVIDIA.
#
# Em setups híbridos (iGPU + dGPU), aplicativos Wayland/GL passam a renderizar
# na dGPU. Para rodar um app NA iGPU: __GLX_VENDOR_LIBRARY_NAME=mesa <app>
export __GLX_VENDOR_LIBRARY_NAME=nvidia

# CUDA toolkit (nvcc, cuBLAS…): os binários não entram no PATH pelo pacote.
# Para desligar: PATH="${PATH//\/usr\/local\/cuda\/bin:/}" nvcc --version
export CUDA_HOME=/usr/local/cuda
export PATH="${CUDA_HOME}/bin:${PATH}"
