import tempfile
import unittest
from pathlib import Path

import scenario


class AffectedScenariosTest(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.write("modules/leaf", "")
        self.write("modules/wrapper", "module leaf '../leaf/main.bicep' = {}")
        self.write("modules/types", "")
        self.write("scenarios/direct", "module leaf '../../modules/leaf/main.bicep' = {}")
        self.write("scenarios/indirect", "module wrapper '../../modules/wrapper/main.bicep' = {}")
        self.write("scenarios/typed", "import { spec } from '../../modules/types/main.bicep'")

    def write(self, directory, text):
        path = self.root / "infra" / directory / "main.bicep"
        path.parent.mkdir(parents=True)
        path.write_text(text)

    def test_selects_only_scenarios_that_depend_on_the_change(self):
        cases = {
            "infra/modules/leaf/main.bicep": ["direct", "indirect"],
            "infra/modules/wrapper/main.bicep": ["indirect"],
            "infra/modules/types/main.bicep": ["typed"],
            "infra/scenarios/typed/main.bicepparam": ["typed"],
            "infra/scenarios/typed/README.md": [],
            "infra/scenarios/deleted/main.bicep": [],
            "AGENTS.md": [],
            "bicepconfig.json": ["direct", "indirect", "typed"],
            "scripts/scenario.py": ["direct", "indirect", "typed"],
        }
        for changed, expected in cases.items():
            with self.subTest(changed):
                self.assertEqual(scenario.affected_scenarios(self.root, [changed]), expected)


class CheckSourceTest(unittest.TestCase):
    path = Path("infra/scenarios/example/main.bicep")
    valid = """targetScope = 'subscription'

// ------------------
//    PARAMETERS
// ------------------

param name string
param location string
param tags object = {}

// ------------------
//    RESOURCES
// ------------------

resource uami 'Microsoft.ManagedIdentity/userAssignedIdentities@2024-11-30' existing = {
  name: 'id'
}

module group '../../modules/resource_group/main.bicep' = {
  name: naming.deploymentName(name, 'rg')
}
"""

    def test_accepts_composition_with_existing_resources(self):
        self.assertEqual(scenario.check_source(self.path, self.valid), [])

    def test_rejects_convention_violations(self):
        cases = {
            "directly created resource": (" existing = {", " = {", "must be created by a module"),
            "ad hoc deployment name": ("naming.deploymentName(name, 'rg')", "'rg'", "naming.deploymentName"),
            "missing tags": ("param tags object = {}\n", "", "'tags' is required"),
            "section order": ("//    PARAMETERS", "//    OUTPUTS", "sections must be"),
            "target scope": ("'subscription'", "'resourceGroup'", "targetScope"),
        }
        for label, (old, new, message) in cases.items():
            with self.subTest(label):
                errors = scenario.check_source(self.path, self.valid.replace(old, new))
                self.assertEqual(len(errors), 1, errors)
                self.assertIn(message, errors[0])


class DocumentationTest(unittest.TestCase):
    template = {
        "definitions": {
            "_1.itemSpec": {
                "type": "object",
                "properties": {"name": {"type": "string"}, "size": {"type": "int", "nullable": True}},
            }
        }
    }

    def test_renders_imported_types_with_their_fields(self):
        node = {
            "type": "array",
            "items": {"$ref": "#/definitions/_1.itemSpec"},
            "metadata": {"description": "Items to create"},
        }
        self.assertEqual(scenario.type_name(self.template, node), "itemSpec[]")
        self.assertEqual(scenario.describe(self.template, node), "Items to create. Fields: `name`, `size?`.")

    def test_renders_defaults_in_bicep_syntax(self):
        node = {"defaultValue": {"scenario": "[parameters('name')]", "enabled": True, "items": []}}
        self.assertEqual(scenario.default(node), "`{ scenario: name, enabled: true, items: [] }`")

    def test_rejects_readme_without_generated_block(self):
        with self.assertRaises(scenario.ScenarioError):
            scenario.replace_block("# Title\n", "parameters", "", "README.md")


if __name__ == "__main__":
    unittest.main()
