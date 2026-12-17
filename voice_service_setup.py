"""Set up FireRedTTS3 Base in a dedicated Python environment on RunPod."""

import os
import shutil
import subprocess
import sys
import sysconfig
from pathlib import Path
from tempfile import TemporaryDirectory
from urllib.request import urlopen

FOLDER = Path(__file__).resolve().parent
ENVIRONMENT = Path(os.environ.get("AVATAR_TTS_ENVIRONMENT") or FOLDER / ".venv").resolve()
PYTHON = ENVIRONMENT / ("Scripts/python.exe" if os.name == "nt" else "bin/python")
MODELS = Path(os.environ.get("AVATAR_TTS_MODELS") or FOLDER / "models").resolve()
SOURCE_REVISION = "7a1f3a7282ff184cc1c7f070556baaf5f08b5216"
SOURCE_URL = f"https://raw.githubusercontent.com/FireRedTeam/FireRedTTS3/{SOURCE_REVISION}"
INFERENCE_FILES = (
    "campp/DTDNN.py",
    "campp/campp.py",
    "campp/layers.py",
    "llm/dit.py",
    "llm/fireredtts3_base.py",
    "llm/modules.py",
    "llm/patch_encoder.py",
    "llm/rotary_embedding.py",
    "redae/redae.py",
    "utils/text_tokenizer.py",
    "utils/utils.py",
    "LICENSE",
)


def install_base_source(use_bf16):
    site_packages = Path(sysconfig.get_path("purelib"))
    package = site_packages / "fireredtts3"
    with TemporaryDirectory(dir=site_packages) as directory:
        staging = Path(directory)
        for filename in INFERENCE_FILES:
            remote_path = filename if filename == "LICENSE" else f"fireredtts3/{filename}"
            with urlopen(f"{SOURCE_URL}/{remote_path}", timeout=30) as response:
                source = response.read().decode("utf-8")
            if filename in {"llm/fireredtts3_base.py", "redae/redae.py"}:
                source = "# Local setup uses PyTorch SDPA.\n" + source.replace("flash_attention_2", "sdpa")
                if not use_bf16:
                    source = source.replace("dtype=torch.bfloat16", "enabled=False")
            staged_file = staging / filename
            staged_file.parent.mkdir(parents=True, exist_ok=True)
            staged_file.write_text(source, encoding="utf-8")

        for filename in INFERENCE_FILES:
            destination = package / filename
            destination.parent.mkdir(parents=True, exist_ok=True)
            (staging / filename).replace(destination)


def main():
    mode = sys.argv[1:]
    if mode != ["--dependencies-only"]:
        raise SystemExit("Use --dependencies-only.")
    if Path(sys.prefix).resolve() != ENVIRONMENT.resolve():
        if not PYTHON.is_file():
            uv = shutil.which("uv")
            if uv is None:
                raise SystemExit("Install uv first.")
            subprocess.run(
                [uv, "venv", "--managed-python", "--allow-existing", "--python", "3.11", "--seed", str(ENVIRONMENT)],
                check=True,
            )
        subprocess.run([str(PYTHON), str(Path(__file__).resolve()), *mode], check=True)
        return

    uv = shutil.which("uv")
    if uv is None:
        raise SystemExit("Install uv first.")
    install = [uv, "pip", "install", "--python", sys.executable]
    cuda_index = os.environ.get("AVATAR_TTS_CUDA_INDEX", "cu128")
    subprocess.run(
        [*install, f"torch==2.8.0+{cuda_index}", f"torchaudio==2.8.0+{cuda_index}",
         "--index", f"https://download.pytorch.org/whl/{cuda_index}"],
        check=True,
    )
    subprocess.run([*install, "transformers==5.6.2", "einops==0.8.2", "soundfile", "python-dotenv"], check=True)
    install_base_source(use_bf16=True)


if __name__ == "__main__":
    main()
