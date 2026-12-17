"""The tool that made a pack's audio, as the pack's manifest names it ("made_with").

The game credits that tool to the player (src/presentation/music_credit.gd), so a packer marks a
pack only when told: with the made_with its caller passes, else with the mark the pack's own earlier
manifest carries. An empty made_with ("") clears the mark. A mark copied in with another pack's
manifest is dropped.
"""
import json


def mark(manifest, own, made_with=None):
    """Sets manifest's made_with for the pack whose current manifest file is own, and returns manifest."""
    manifest.pop('made_with', None)
    held = json.loads(own.read_text()).get('made_with') if own.exists() else None
    chosen = held if made_with is None else made_with
    if chosen:
        manifest['made_with'] = chosen
    return manifest
