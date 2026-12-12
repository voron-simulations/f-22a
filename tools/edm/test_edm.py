"""Checks the EDM reader against the cockpit model, and that HUD/glass.lua still matches the model.

Usage, from the repository root: uv run python -m unittest discover tools/edm
"""
import os
import re
import unittest

import edm
import hud_glass

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..')
MODEL = os.path.join(ROOT, 'Cockpit', 'Shape', 'Cockpit_F-22A.EDM')
GLASS_LUA = os.path.join(ROOT, 'Cockpit', 'Scripts', 'HUD', 'glass.lua')

NUMBER = r'-?\d+(?:\.\d+)?'


def _numbers(text):
    return tuple(float(n) for n in re.findall(NUMBER, text))


def _glass_lua():
    with open(GLASS_LUA, encoding='utf-8') as f:
        lua = f.read()
    outline = re.search(r'outline = \{(.*?)\n\t\},', lua, re.S).group(1)
    return {
        'center': _numbers(re.search(r'HUD_GLASS = \{\s*center = \{([^}]*)\}', lua).group(1)),
        'tilt': float(re.search(r'tilt = (' + NUMBER + ')', lua).group(1)),
        'outline': [_numbers(point) for point in re.findall(r'\{([^{}]*)\}', outline)],
        'frame_center': _numbers(re.search(r'HUD_FRAME = \{.*?center\s*= \{([^}]*)\}', lua, re.S).group(1)),
    }


class CockpitModel(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.model = edm.read(MODEL)  # asserts the whole file was consumed

    def test_finds_the_display_connectors(self):
        names = {c['name'] for c in self.model['objects']['CONNECTORS']}
        self.assertTrue({'MFD-CENTER', 'PMFD-CENTER', 'ICP_DISPLAY_CENTER', 'ICP_DISPLAY_BOTTOM'} <= names)

    def test_icp_frame_is_a_vertical_plane_facing_the_pilot(self):
        # glass.lua relies on this: the HUD frame borrows these connectors
        by_name = {c['name']: c for c in self.model['objects']['CONNECTORS']}
        center, down, right = (edm.connector_position(self.model, by_name['ICP_DISPLAY_' + s])
                               for s in ('CENTER', 'BOTTOM', 'RIGHT'))
        self.assertAlmostEqual(center[0], down[0], places=4)
        self.assertAlmostEqual(center[0], right[0], places=4)
        self.assertLess(down[1], center[1])
        self.assertGreater(right[2], center[2])

    def test_glass_lua_matches_the_model(self):
        measured, written = hud_glass.measure(self.model), _glass_lua()
        self.assertEqual(measured['center'], written['center'])
        self.assertEqual(measured['tilt'], written['tilt'])
        self.assertEqual([tuple(p) for p in measured['outline']], written['outline'])
        self.assertEqual(measured['frame_center'], written['frame_center'])


if __name__ == '__main__':
    unittest.main()
