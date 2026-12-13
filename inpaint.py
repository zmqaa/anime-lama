import argparse
import hashlib
import json
import os
from pathlib import Path
from time import perf_counter

import numpy as np
from PIL import Image
import torch


MODEL_PATH = Path(__file__).resolve().parent / "models" / "anime-manga-big-lama.pt"
MODEL_SHA256 = "479d3afdcb7ed2fd944ed4ebcc39ca45b33491f0f2e43eb1000bd623cfb41823"


def _read_model(device):
    # TorchScript's Windows filename loader can reject non-ASCII directories.
    with MODEL_PATH.open("rb") as stream:
        return torch.jit.load(stream, map_location=device).eval()


@torch.inference_mode()
def load_model(preference=None):
    preference = preference or os.environ.get("ANIME_LAMA_DEVICE", "auto")
    if preference not in ("auto", "cpu", "cuda"):
        raise ValueError("ANIME_LAMA_DEVICE must be auto, cpu or cuda")
    with MODEL_PATH.open("rb") as weight:
        if hashlib.file_digest(weight, "sha256").hexdigest() != MODEL_SHA256:
            raise ValueError(f"Model checksum mismatch: {MODEL_PATH}")

    started = perf_counter()
    model = None
    fallback = None
    if preference != "cpu":
        try:
            if not torch.cuda.is_available():
                raise RuntimeError("CUDA 不可用")
            device = torch.device("cuda:0")
            torch.cuda.init()
            torch.cuda.reset_peak_memory_stats(device)
            model = _read_model(device)
            # Exercise the model's FFT kernels too, not just driver discovery.
            model(torch.zeros(1, 3, 64, 64, device=device), torch.zeros(1, 1, 64, 64, device=device))
            torch.cuda.synchronize(device)
        except (RuntimeError, AssertionError, OSError) as exc:
            if preference == "cuda":
                raise
            model = None
            fallback = str(exc)
    if model is None:
        device = torch.device("cpu")
        model = _read_model(device)
    load_seconds = perf_counter() - started
    return model, {
        "device": device.type,
        "fallback": fallback,
        "gpu": torch.cuda.get_device_name(device) if device.type == "cuda" else None,
        "torch": torch.__version__,
        "cuda_runtime": torch.version.cuda,
        "model_load_seconds": round(load_seconds, 4),
    }


@torch.inference_mode()
def repair_image(model, source, source_mask):
    mode = "RGBA" if "A" in source.getbands() or "transparency" in source.info else "RGB"
    original = np.array(source.convert(mode))
    mask = np.array(source_mask.convert("L")) > 0
    height, width = original.shape[:2]
    if mask.shape != (height, width):
        raise ValueError(f"Mask must match the image size ({width} x {height}).")
    if not mask.any():
        raise ValueError("Mask is empty. Mark the region to repair in white.")
    device = next(model.parameters()).device
    cuda = device.type == "cuda"

    # IOPaint LaMa uses RGB in [0, 1], a binary mask and dimensions divisible by 8.
    started = perf_counter()
    padding = tuple((0, max(32, length + (-length % 8)) - length) for length in (height, width))
    rgb = np.pad(original[:, :, :3], (*padding, (0, 0)), mode="symmetric")
    padded_mask = np.pad(mask, padding, mode="symmetric")
    image_tensor = torch.from_numpy(rgb).permute(2, 0, 1).unsqueeze(0)
    image_tensor = image_tensor.to(device, dtype=torch.float32).div_(255)
    mask_tensor = torch.from_numpy(padded_mask).unsqueeze(0).unsqueeze(0).to(device, dtype=torch.float32)
    prediction = model(image_tensor, mask_tensor)
    if prediction.device != device or prediction.shape != image_tensor.shape:
        raise RuntimeError(f"Unexpected model output: {prediction.device}, {prediction.shape}")
    if cuda:
        torch.cuda.synchronize(device)
    inference_seconds = perf_counter() - started
    peak_mib = torch.cuda.max_memory_allocated(device) / 1024**2 if cuda else 0
    reserved_mib = torch.cuda.max_memory_reserved(device) / 1024**2 if cuda else 0

    repaired = prediction[0, :, :height, :width].permute(1, 2, 0).mul(255).round().clamp(0, 255)
    result = original.copy()
    result[mask, :3] = repaired.to(dtype=torch.uint8).cpu().numpy()[mask]
    image = Image.fromarray(result)
    image.info.update({key: source.info[key] for key in ("icc_profile", "exif", "dpi") if key in source.info})
    return image, {
        "device": device.type,
        "image_inference_seconds": round(inference_seconds, 4),
        "cuda_peak_allocated_mib": round(peak_mib, 2),
        "cuda_peak_reserved_mib": round(reserved_mib, 2),
        "image_size": [width, height],
        "mask_pixels": int(mask.sum()),
    }


def repair(image_path, mask_path, output_path):
    if output_path.suffix.lower() != ".png":
        raise ValueError("Output must be PNG to preserve pixels exactly.")
    if output_path.resolve() in (image_path.resolve(), mask_path.resolve()):
        raise ValueError("Output must be distinct from the image and mask paths.")
    model, load_stats = load_model()
    with Image.open(image_path) as source, Image.open(mask_path) as mask:
        result, stats = repair_image(model, source, mask)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    result.save(output_path, **result.info)
    return {**load_stats, **stats, "output": str(output_path.resolve())}


def main():
    parser = argparse.ArgumentParser(description="Repair a masked image with Anime-Manga-Big-LaMa.")
    parser.add_argument("image", type=Path)
    parser.add_argument("mask", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    print(json.dumps(repair(args.image, args.mask, args.output), indent=2))


if __name__ == "__main__":
    main()
