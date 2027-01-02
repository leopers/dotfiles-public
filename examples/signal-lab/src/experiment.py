"""A small experiment in discrete-time signal processing."""

import numpy as np
from numpy.typing import NDArray


def lowpass(signal: NDArray, taps: int = 21) -> NDArray:
    """Suppress high-frequency noise with a moving average."""
    kernel = np.ones(taps) / taps
    return np.convolve(signal, kernel, mode="same")


def snr(reference: NDArray, estimate: NDArray) -> float:
    noise = reference - estimate
    return float(10 * np.log10(np.mean(reference**2) / np.mean(noise**2)))


# %% Generate a reproducible experiment
rng = np.random.default_rng(42)
sample_rate = 1000
t = np.arange(sample_rate) / sample_rate
clean = np.sin(2 * np.pi * 8 * t)
signal = clean + 0.2 * rng.standard_normal(t.size)

# %% Filter and evaluate
filtered = lowpass(signal)
snr_before = snr(clean, signal)
snr_after = snr(clean, filtered)
print(f"Input SNR:  {snr_before:.2f} dB")
print(f"Output SNR: {snr_after:.2f} dB")

# %% Visualize
from pathlib import Path
import matplotlib.pyplot as plt

fig, ax = plt.subplots(figsize=(10, 4.5), layout="constrained")
ax.plot(t, signal, color="#94a3b8", alpha=0.65, linewidth=0.8, label="Noisy input")
ax.plot(t, clean, color="#2563eb", linewidth=1.5, label="Reference")
ax.plot(t, filtered, color="#dc2626", linewidth=1.5, label="Filtered")
ax.set(xlim=(0, 0.5), xlabel="Time (s)", ylabel="Amplitude",
       title="Moving-average filtering")
ax.legend(loc="upper right", frameon=False, ncol=3)
ax.grid(alpha=0.15)
Path("build").mkdir(exist_ok=True)
fig.savefig("build/signal.png", dpi=160)
plt.show()
