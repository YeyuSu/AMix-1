from setuptools import setup
from torch.utils.cpp_extension import BuildExtension, CppExtension
import os

ROOT = os.path.dirname(os.path.abspath(__file__))

setup(
    name="openfold_attn_stub",
    ext_modules=[
        CppExtension(
            name="attn_core_inplace_cuda",
            sources=[
                os.path.join(ROOT, "openfold/utils/kernel/csrc/softmax_cuda.cpp"),
                os.path.join(ROOT, "openfold/utils/kernel/csrc/softmax_cuda_stub.cpp"),
            ],
            include_dirs=[
                os.path.join(ROOT, "openfold/utils/kernel/csrc/"),
            ],
            extra_compile_args={"cxx": ["-O3"]},
        )
    ],
    cmdclass={"build_ext": BuildExtension},
)
