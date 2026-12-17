"""The tool that made a pack's audio, as the pack's manifest names it ("made_with").

The game credits that tool to the player (src/presentation/music_credit.gd), so a packer marks a
pack only when told: with the made_with its caller passes, else with the mark the pack's own earlier
manifest carries. A mark copied in with another pack's manifest is dropped.
"""
import json


def mark(manifest, own, made_with=None):
    """Sets manifest's made_with for the pack whose current manifest file is own, and returns manifest."""
    manifest.pop('made_with', None)
    held = json.loads(own.read_text()).get('made_with') if own.exists() else None
    if made_with or held:
        manifest['made_with'] = made_with or held
    return manifest
