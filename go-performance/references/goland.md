# Optional GoLand diagnostics

Use available project and IDE capabilities. Fall back to the [Go CLI](benchmarking.md) when integration is absent. Existing pprof files can be analyzed without starting the application.

## From request to source

1. When the GoLand OpenTelemetry plugin, MCP tools or connected observability system offers a dependency map, use it to identify the service. Otherwise reconstruct the path from trace identifiers and span relationships. Compare typical and slow requests with correlated logs and metrics. Record version and interval.
2. Import a compatible pprof profile for the build or select a run configuration reproducing inputs, parameters and concurrency. When goland-profiler and profiler MCP tools are available use them to select, run and inspect the configuration. Verify that representative work occurred during recording.
3. Compare self and cumulative cost in the function list. Inspect wide flame-graph branches in the selected unit. Width represents stack weight and horizontal position does not encode time. Follow application callers through the graph or tree to line-level annotations.
4. For measured memory costs check escape explanations and struct padding in Go Optimization where available. Verify format and consumer compatibility before automated field reordering.
5. Record function, line, profile type, unit and branch contribution. For comparison reproduce IDE settings, build tags and inputs in a [control run](benchmarking.md) without profiling. Check Go and PGO. Separate IDE findings from independent evidence.

## Reproducibility

Match working directory, SDK, environment, fixtures, compiler and debugger settings. Debug flags that disable optimization or inlining can change hot paths and escapes. Use the exact measured executable and profile in CLI analysis. With screenshots or top functions alone, identify missing stacks and units. Avoid inferring missing values from image width.

## SDK changes and overhead

Verify the embedded Go version and IDE build settings. For a toolchain change repeat the [four-build comparison](pgo.md) with the same data. Compare equal loads with and without recording. Identify unknown settings and overhead when only IDE evidence exists. Match go.work, local replace targets, GODEBUG and launch locale against environment.json from the CLI control.
