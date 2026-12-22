import tempfile
import unittest
import check_codeql_sarif as gate


def sarif(score=None, level="warning", found=True):
    props = {} if score is None else {"security-severity": score}
    return {"version": "2.1.0", "runs": [{
        "tool": {"driver": {"rules": [{"id": "test/rule", "properties": props,
                    "defaultConfiguration": {"level": level}}]}},
        "results": [{"ruleId": "test/rule"}] if found else []
    }]}


class GateTest(unittest.TestCase):
    def test_no_findings(self):
        self.assertEqual(gate.blocked(sarif(found=False)), [])

    def test_warning_and_medium(self):
        self.assertEqual(gate.blocked(sarif("6.9")), [])

    def test_high_and_critical(self):
        for score in ["7.0", "9.8", 10]:
            self.assertEqual(gate.blocked(sarif(score)), ["test/rule"])

    def test_error(self):
        self.assertEqual(gate.blocked(sarif(level="error")), ["test/rule"])

    def test_invalid_missing_rule(self):
        data = sarif()
        data["runs"][0]["results"][0]["ruleId"] = "missing"
        with self.assertRaises(ValueError):
            gate.blocked(data)

    def test_invalid_severity(self):
        with self.assertRaises(ValueError):
            gate.blocked(sarif("NaN"))

    def test_missing_sarif(self):
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaises(ValueError):
                gate.main(directory)

if __name__ == "__main__":
    unittest.main()
