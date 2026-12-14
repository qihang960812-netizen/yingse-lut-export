#!/usr/bin/env python3
"""Generate the six original 33-point 3D LUTs. Requires Python 3 and NumPy.

Input is normalized S-Log3 / S-Gamut3.Cine RGB. Output is display-referred
SDR RGB with BT.709 primaries. The rendering choices are unique to this demo.
Sony's public transfer function and chromaticities are documented on pp. 7–8.
https://www.sony.jp/ls-camera/knowledge/pdf/TechnicalSummary_for_S-Gamut3Cine_S-Gamut3_S-Log3_V1_00.pdf
"""
from pathlib import Path
import numpy as np

NAMES = ["01_Neutral", "02_Honey", "03_CoolMist", "04_TealAmber", "05_Rose", "06_Silver"]
SIZE = 33


def to_xyz(xy):
    """From RGB primary coordinates to a D65-normalized RGB-to-XYZ matrix."""
    x, y = np.array(xy).T
    basis = np.array([x, y, 1 - x - y]) / y
    white = np.array([.3127, .3290, .3583]) / .3290
    return basis * np.linalg.solve(basis, white)


CINE = to_xyz([(.766, .275), (.225, .800), (.089, -.087)])
REC709 = to_xyz([(.640, .330), (.300, .600), (.150, .060)])
CINE_TO_709 = np.linalg.solve(REC709, CINE)
TO_CINE = np.linalg.inv(CINE_TO_709)


def encode(linear709):
    x = np.maximum(0, linear709 @ TO_CINE.T)
    return np.where(x >= .01125, 420 + 261.5 * np.log10((x + .01) / .19),
                    95 + x * (171.2102946929 - 95) / .01125) / 1023


def decode(log):
    cv = log * 1023
    x = np.where(cv >= 171.2102946929, .19 * 10 ** ((cv - 420) / 261.5) - .01,
                 (cv - 95) * .01125 / (171.2102946929 - 95))
    return x @ CINE_TO_709.T


def luma(rgb):
    return rgb @ np.array([.2126, .7152, .0722])[:, None]


def grade(linear, index):
    # A soft shoulder for reflections. Each look includes the Log conversion.
    gain = [(1, 1, 1), (1.34, 1.05, .67), (.77, 1.04, 1.27),
            (1.16, .98, .81), (1.35, 1.02, 1.07), (1, 1, 1)][index]
    x = np.maximum(0, linear * gain)
    x = np.where(x <= .32, x, .32 + .68 * (1 - np.exp(-np.maximum(x - .32, 0) / .68)))
    rgb = np.where(x < .018, 4.5 * x, 1.099 * x ** .45 - .099)
    y = luma(rgb)
    rgb = y + (rgb - y) * [1.03, 1.09, .76, 1.15, .72, 0][index]
    if index == 1:  # Honey
        rgb = np.maximum(rgb, 0) ** 1.03
        rgb = .96 * rgb + [.049, .022, .009]
    elif index == 2:  # Cool Mist
        rgb = rgb * .91 + [.018, .056, .092]
    elif index == 3:  # Teal & Amber
        rgb = (rgb - .41) * 1.14 + .41
        rgb += (1 - y) ** 2 * [-.065, .071, .111] + y ** 2 * [.12, .032, -.063]
    elif index == 4:  # Rose
        rgb = rgb * .85 + [.141, .082, .126]
    elif index == 5:  # Silver
        mono = np.clip((y - .42) * 1.21 + .438, 0, 1)
        rgb = np.repeat(mono, 3, axis=-1)
    return np.clip(rgb, 0, 1)


def write():
    out = Path(__file__).resolve().parents[1] / 'Samples' / 'LUTs'
    out.mkdir(exist_ok=True, parents=True)
    assert np.allclose(encode(np.array([.18] * 3)) * 1023, 420)
    assert np.allclose(decode(encode(np.eye(3))), np.eye(3))
    # .cube stores its red coordinate fastest, then green, then blue.
    ramp = np.linspace(0, 1, SIZE)
    b, g, r = np.meshgrid(ramp, ramp, ramp, indexing="ij")
    linear = decode(np.stack([r, g, b], axis=-1).reshape(-1, 3))
    for index, name in enumerate(NAMES):
        values = grade(linear, index)
        assert values.shape == (SIZE**3, 3) and np.isfinite(values).all()
        with (out / (name + ".cube")).open("w", encoding="ascii", newline="\n") as f:
            f.write(f'TITLE "YingSe {name}"\n')
            f.write("# S-Log3 / S-Gamut3.Cine to SDR, BT.709 primaries\n")
            f.write(f"LUT_3D_SIZE {SIZE}\nDOMAIN_MIN 0 0 0\nDOMAIN_MAX 1 1 1\n")
            np.savetxt(f, values, fmt="%.5f")


if __name__ == "__main__":
    write()
