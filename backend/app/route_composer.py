"""Build route candidates from verified, walkable trail segments only.

The current repository has official route names and waypoint order but no
verified trail polylines or junction coordinates. The empty network therefore
produces no custom route until C adds sourced segments to shared/trail_network.json.
"""

from __future__ import annotations

import json
import math
from pathlib import Path
from typing import Any

NETWORK_PATH = Path(__file__).resolve().parents[2] / "shared" / "trail_network.json"


def load_network() -> dict[str, Any]:
    return json.loads(NETWORK_PATH.resolve().read_text(encoding="utf-8"))


def compose_routes(
    network: dict[str, Any],
    target_distance_km: float,
    *,
    avoid_near: tuple[float, float] | None = None,
    avoid_radius_m: float = 250,
    limit: int = 3,
) -> list[dict[str, Any]]:
    """Return loop candidates within 25% of target, avoiding a venue buffer.

    Segments must have `verified: true`, `walkable: true`, and source-backed
    endpoint/polyline coordinates. Avoidance is geometric distance to segment
    vertices; it is a conservative MVP filter, not an acoustic/noise model.
    """
    nodes = {n["id"]: n for n in network.get("nodes", []) if _valid_node(n)}
    adjacency: dict[str, list[dict[str, Any]]] = {node_id: [] for node_id in nodes}
    for segment in network.get("segments", []):
        if not segment.get("verified") or not segment.get("walkable"):
            continue
        start, end = segment.get("from"), segment.get("to")
        distance = segment.get("distance_km")
        points = segment.get("coordinates")
        if start not in nodes or end not in nodes or not isinstance(distance, (int, float)) or distance <= 0:
            continue
        if not _valid_polyline(points):
            continue
        if avoid_near and _near_buffer(points, avoid_near, avoid_radius_m):
            continue
        adjacency[start].append({**segment, "from": start, "to": end})
        if segment.get("bidirectional", True):
            adjacency[end].append({**segment, "from": end, "to": start})

    candidates: list[dict[str, Any]] = []
    tolerance = target_distance_km * 0.25

    def walk(origin: str, current: str, visited: set[str], path: list[dict[str, Any]], total: float) -> None:
        if path and current == origin:
            if abs(total - target_distance_km) <= tolerance:
                candidates.append({
                    "distance_km": round(total, 2),
                    "node_ids": [path[0]["from"]] + [segment["to"] for segment in path],
                    "segment_ids": [segment["id"] for segment in path],
                    "waypoints": [nodes[node_id]["name"] for node_id in ([path[0]["from"]] + [s["to"] for s in path])],
                    "verified": True,
                    "avoidance": "venue_buffer" if avoid_near else None,
                })
            return
        if total > target_distance_km + tolerance or len(path) >= len(nodes):
            return
        for segment in adjacency.get(current, []):
            next_node = segment["to"]
            if next_node != origin and next_node in visited:
                continue
            if next_node == origin and len(path) < 2:
                continue
            walk(origin, next_node, visited | {next_node}, path + [segment], total + float(segment["distance_km"]))

    for node_id in nodes:
        walk(node_id, node_id, {node_id}, [], 0.0)

    # Each loop can be found from every starting node and in either direction.
    unique: dict[tuple[str, ...], dict[str, Any]] = {}
    for candidate in candidates:
        key = tuple(sorted(candidate["segment_ids"]))
        unique.setdefault(key, candidate)
    return sorted(unique.values(), key=lambda item: abs(item["distance_km"] - target_distance_km))[:limit]


def _valid_node(node: dict[str, Any]) -> bool:
    return bool(node.get("id") and node.get("name") and _valid_coordinate(node.get("coordinate")))


def _valid_coordinate(value: Any) -> bool:
    return (
        isinstance(value, list)
        and len(value) == 2
        and all(isinstance(v, (int, float)) for v in value)
        and -180 <= value[0] <= 180
        and -90 <= value[1] <= 90
    )


def _valid_polyline(value: Any) -> bool:
    return isinstance(value, list) and len(value) >= 2 and all(_valid_coordinate(point) for point in value)


def _near_buffer(points: list[list[float]], center: tuple[float, float], radius_m: float) -> bool:
    lat, lng = center
    for point in points:
        point_lng, point_lat = point
        dy = (point_lat - lat) * 111_000
        dx = (point_lng - lng) * 111_000 * math.cos(math.radians(lat))
        if (dx * dx + dy * dy) ** 0.5 <= radius_m:
            return True
    return False
