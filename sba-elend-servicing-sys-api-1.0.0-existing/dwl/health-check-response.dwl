%dw 2.0
output application/json
---
{
  correlationId: uuid(),
  timestamp: now() as String {format: "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'"},
  status: "OK",
  env: "dev",
  appId: 0,
  commonsLibrary: {
    group: "d0bdc583-272a-429e-ae0f-e08b36c7581f",
    artifact: "sba-api-core",
    version: "1.0.0"
  },
  service: {
    group: "com.mycompany",
    artifact: "sba-elend-servicing-sys-api",
    version: "1.0.0-SNAPSHOT"
  },
  specification: {
    group: "d0bdc583-272a-429e-ae0f-e08b36c7581f",
    artifact: "sba_elend_servicing_sys_api",
    version: "1.0.0"
  }
}
