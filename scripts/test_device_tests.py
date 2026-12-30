"""Every Android device test has to run somewhere, or say why it does not."""

import unittest
from pathlib import Path

from device_tests import BY_HAND, GROUPS, ROOT, problems, read_groups, test_classes


class DeviceTestGroups(unittest.TestCase):
    def test_every_class_has_exactly_one_place(self):
        groups = read_groups((ROOT / GROUPS).read_text(encoding="utf-8"))
        self.assertEqual([], problems(groups, test_classes(ROOT)))

    def test_the_workflow_runs_every_group(self):
        groups = read_groups((ROOT / GROUPS).read_text(encoding="utf-8"))
        workflow = (Path(ROOT) / ".github/workflows/android.yml").read_text(encoding="utf-8")
        run = ", ".join(name for name in groups if name != BY_HAND)
        self.assertTrue(f"group: [{run}]" in workflow, f"android.yml has to run these groups: {run}")

    def test_forgotten_removed_repeated_and_unexplained_classes_are_named(self):
        groups = read_groups("[one]\na.A\na.Gone # note\n[two]\na.A\n[by hand]\na.B\na.C needs a phone\n")
        self.assertEqual(
            ["a.New runs nowhere. Add it to a group in " + GROUPS + ".", "a.Gone is listed but does not exist.",
             "a.A is in more than one group.", "a.B is left to be run by hand without a reason."],
            problems(groups, {"a.A", "a.B", "a.C", "a.New"}))

    def test_lines_outside_a_group_and_method_names_are_refused(self):
        for text in ("a.A\n", "[one]\na.A#method\u200b\n[", "[one]\na.A,a.B\n", "[one]\na.A\na.A\n"):
            with self.subTest(text), self.assertRaises(ValueError):
                read_groups(text)


if __name__ == "__main__":
    unittest.main()
