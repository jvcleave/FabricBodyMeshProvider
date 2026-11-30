"""Map the three CC0 Faceunits 01 targets to the exported HM08 body vertex order."""
import argparse
import hashlib
import json
import struct
from decimal import Decimal
from pathlib import Path


def body_corners(base):
    corners = {}
    indices = hashlib.sha256()
    for line in base.read_text().splitlines():
        fields = line.split()
        if fields[:1] != ["f"]:
            continue
        polygon = [tuple(int(index) - 1 for index in pair.split("/")[:2]) for pair in fields[1:]]
        if any(vertex >= 13380 for vertex, _ in polygon):
            continue  # HM08 fitting helpers are absent from the exported body.
        for offset in range(1, len(polygon) - 1):
            for corner in (polygon[0], polygon[offset], polygon[offset + 1]):
                indices.update(struct.pack("<I", corners.setdefault(corner, len(corners))))
    if len(corners) != 14517 or indices.hexdigest() != "4c29f318e20b87a2c0ddce3689fa0ab285ee390fc02e5f3a017736df772a3661":
        raise ValueError("Expected the canonical HM08 body triangulation")
    return [vertex for vertex, texture in corners]


def deltas(target, source_vertices):
    moves = {}
    for line in target.read_text().splitlines():
        fields = line.split()
        if not fields or fields[0].startswith("#"):
            continue
        vertex = int(fields[0])
        move = [Decimal(component) * 1000 for component in fields[1:]]
        if vertex in moves or len(move) != 3 or any(value != int(value) for value in move):
            raise ValueError(f"Invalid Faceunits record in {target.name}")
        moves[vertex] = [int(value) for value in move]
    return [[index, *moves[source]] for index, source in enumerate(source_vertices)
            if source in moves and any(moves[source])]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("base_obj", type=Path)
    parser.add_argument("targets_directory", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    vertices = body_corners(args.base_obj)
    first = {}
    seams = []
    for index, source in enumerate(vertices):
        representative = first.setdefault(source, index)
        if representative != index:
            seams.append([index, representative])
    fields = {"uvSeams": seams}
    for name in ("jawOpen", "eyeBlinkLeft", "eyeBlinkRight"):
        fields[name] = deltas(args.targets_directory / (name + ".target"), vertices)
    # Keep each sparse vertex record on its own line for asset review.
    arrays = [f'  "{key}": [\n' + ",\n".join("    " + json.dumps(row) for row in rows) + "\n  ]"
              for key, rows in fields.items()]
    args.output.write_text("{\n" + ",\n".join(arrays) + "\n}\n")


if __name__ == "__main__":
    main()
