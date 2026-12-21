///|
fn as_result(f : Finding, level : String) -> Json {
  let location = "\{f.source}#\{f.path}"
  {
    "ruleId": Json::string(f.code),
    "level": Json::string(level),
    "message": { "text": Json::string(f.message) },
    "locations": [
      {
        "logicalLocations": [
          {
            "name": Json::string(f.resource),
            "fullyQualifiedName": Json::string(location),
          },
        ],
      },
    ],
    "properties": {
      "source": Json::string(f.source),
      "pointer": Json::string(f.path),
    },
  }
}

///|
/// Export logical locations, never fabricated line numbers. A pointer works
/// even if the user sends a minified bundle over a pipe.
pub fn to_sarif(report : Report) -> Json {
  let results = report.findings.map(f => as_result(f, "error"))
  for note in report.notes {
    results.push(as_result(note, "note"))
  }
  {
    "$schema": "https://json.schemastore.org/sarif-2.1.0.json",
    "version": "2.1.0",
    "runs": [
      {
        "tool": {
          "driver": {
            "name": "Kube Route Lint",
            "informationUri": "https://github.com/dmulizhihui/kube-route-lint",
          },
        },
        "results": Json::array(results),
      },
    ],
  }
}
