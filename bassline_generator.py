#!/usr/bin/env python3
"""
Bassline Generator - Writes an MMA bass line for a key, scale, and genre.
Exports one MIDI file for an Ardour synth track.
"""

import argparse
import random

from melody_generator import generate_mma_accompaniment, load_mma_genre


def main():
    parser = argparse.ArgumentParser(
        description="Write an MMA bass line for a key, major or minor scale, and genre.",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
  python bassline_generator.py --key E --scale minor --genre pop --bars 4 --tempo 140
  python bassline_generator.py --key Bb --scale major --genre jazz --bars 8 --tempo 120 --seed 7
        """,
    )
    parser.add_argument(
        "--key", "-k",
        required=True,
        help="Key signature (C, C#, Db, D, Eb, F#, Bb, and the other menu spellings).",
    )
    parser.add_argument(
        "--scale", "-s",
        required=True,
        choices=["major", "minor"],
        help="major or minor.",
    )
    parser.add_argument(
        "--genre", "-g",
        required=True,
        help="Genre id or display name from genres.json.",
    )
    parser.add_argument(
        "--tempo", "-t",
        type=int,
        required=True,
        help="Tempo in BPM.",
    )
    parser.add_argument(
        "--bars", "-b",
        type=int,
        default=4,
        help="Number of bars (default: 4).",
    )
    parser.add_argument(
        "--output", "-o",
        default="bassline.mid",
        help="Output MIDI filename (default: bassline.mid).",
    )
    parser.add_argument(
        "--seed",
        type=int,
        default=None,
        help="Random seed for a repeatable chord loop.",
    )
    args = parser.parse_args()
    if args.bars < 1:
        parser.error("--bars must be at least 1")
    if args.seed is not None:
        random.seed(args.seed)
        print(f"Using random seed: {args.seed}")
    print(f"Generating bassline for {args.bars} bars...")
    try:
        profile, groove_entry = load_mma_genre(args.genre)
        scale_name = generate_mma_accompaniment(
            args.key,
            args.scale,
            groove_entry["groove"],
            args.bars,
            args.tempo,
            args.output,
            part="bass",
        )
    except (ValueError, FileNotFoundError, OSError) as exc:
        print(f"Error: {exc}")
        return 1
    print(f"Genre: {profile.get('displayName')} ({profile.get('id')})")
    print(f"Resolved scale: {scale_name}")
    print(f"Bassline saved to {args.output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
