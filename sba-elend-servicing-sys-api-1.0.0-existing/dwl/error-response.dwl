%dw 2.0
output application/json skipNullOn="everywhere"
---
{
  correlationId: uuid(),
  timestamp: now() as String {format: "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'"},
  status: vars.httpStatus default 400,
  message: vars.errorMessage default "Bad request",
  description: vars.errorDescription default null
}
