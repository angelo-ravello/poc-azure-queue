# Build-time configuration: what the jar is compiled with

> Spanish version: [build-time-config.es.md](build-time-config.es.md)

Most Quarkus properties are read when the app starts. Some are **fixed at build time**: Quarkus reads them during `mvn package` and bakes them into `target/quarkus-app`. Changing them later, with an environment variable on the pod, has no effect. This document shows how to see which build-time values a jar was built with, and how log levels below `DEBUG` (the main build-time trap) work.

## 1. See the build-time values of a build

Pass `quarkus.config-tracking.enabled=true` to the build. Quarkus writes every build-time property it read, with its final value, to `.quarkus/quarkus-prod-config-dump` (`prod` is the build profile of `mvn package`):

```shell
mvn clean package -DskipTests -Dquarkus.config-tracking.enabled=true
grep "log" .quarkus/quarkus-prod-config-dump
```

In cmd, use `findstr` instead of `grep`:

```bat
mvn clean package -DskipTests -Dquarkus.config-tracking.enabled=true
findstr "log" .quarkus\quarkus-prod-config-dump
```

Example output of a default build:

```properties
quarkus.log.min-level=DEBUG
```

The file lists build-time properties only, about 200 of them. Runtime properties (`app.*`, `quarkus.log.category.*.level`, URLs, secrets) are not in it, so it is safe to read and share. It is overwritten by every build and git-ignored.

## 2. Log levels: `min-level` (build) and `level` (runtime)

Each log category has two properties:

| Property                                                                | When it is read | What it does                                                          |
| ----------------------------------------------------------------------- | --------------- | --------------------------------------------------------------------- |
| `quarkus.log.category."<name>".min-level` (and `quarkus.log.min-level`) | Build time      | Lowest level the jar can ever log for that category. Default `DEBUG`. |
| `quarkus.log.category."<name>".level` (and `quarkus.log.level`)         | Runtime         | Level actually logged. Can change per environment without rebuilding. |

A message is logged only if it passes both. Asking for `TRACE` at runtime on a jar built with the default `min-level` logs `DEBUG` at most, and Quarkus warns at startup:

```text
WARN  [io.qu.ru.lo.LoggingSetupRecorder] Log level TRACE for category 'io.quarkus.arc' set below minimum logging level DEBUG, promoting it to DEBUG. Set the build time configuration property 'quarkus.log.category."io.quarkus.arc".min-level' to 'TRACE' to avoid this warning
```

### Getting `TRACE` for one category

Lower the minimum at build time, then choose the level at runtime. Build with the minimum set by an environment variable (category `io.quarkus.arc` as the example; the quotes and dots of the name become `__` and `_`):

```shell
QUARKUS_LOG_CATEGORY__IO_QUARKUS_ARC__MIN_LEVEL=TRACE mvn clean package -DskipTests -Dquarkus.config-tracking.enabled=true
```

```bat
set QUARKUS_LOG_CATEGORY__IO_QUARKUS_ARC__MIN_LEVEL=TRACE&& mvn clean package -DskipTests -Dquarkus.config-tracking.enabled=true
```

In cmd, write no space before `&&`: a space becomes part of the value.

The dump confirms it:

```properties
quarkus.log.category."io.quarkus.arc".min-level=TRACE
```

Then turn `TRACE` on only where you want it, at runtime, for example in the pod of the development environment:

```shell
QUARKUS_LOG_CATEGORY__IO_QUARKUS_ARC__LEVEL=TRACE java -jar target/quarkus-app/quarkus-run.jar
```

Without that runtime variable, the same jar logs no `TRACE` lines: `min-level` only allows `TRACE`, it does not turn it on.

### Does a lower `min-level` cost performance?

`min-level` is part of the jar: setting the runtime `level` back to `INFO` does not undo it, only a rebuild does. In a **JVM build** (this project), `min-level` only caps the runtime level: every log call does the same runtime level check either way, so `min-level=TRACE` with runtime `level=INFO` costs the same as the default. The build-time optimization exists only for **native builds** (GraalVM): there Quarkus generates code that turns `isTraceEnabled()` and similar checks below `min-level` into the constant `false`, so the compiler removes those log calls from the binary. That step (`LoggingResourceProcessor.setUpMinLevelLogging`) runs only when the build is native, which is why `min-level` must be known at build time.

The rule that matters for load tests: **test the same artifact you deploy**. If production is built with the default `min-level`, run the load tests on a jar built the same way.

## 3. One artifact or one per environment

Prefer **one jar for every environment**, with differences only in runtime variables. Building a different jar per environment means certification and load tests measure an artifact that never reaches production.

Two ways to apply that to build-time properties:

1. **Same build-time value everywhere** (recommended when the cost is acceptable). Put the `min-level` in `application.yml` for the categories you may need to trace, and turn `TRACE` on only with the runtime `level` variable in the environments that want it:

   ```yaml
   quarkus:
     log:
       category:
         "io.quarkus.arc":
           min-level: TRACE
   ```

2. **Different builds** (only when the jar must differ). The CI job of each environment sets the build-time variable before `mvn package`, as in section 2. Keep the config dump of each build as a pipeline artifact, so it is clear what each jar was compiled with.

For `mvn quarkus:dev` only, a `%dev` entry is enough, since dev mode builds with the `dev` profile and never produces the deployed jar:

```yaml
"%dev":
  quarkus:
    log:
      category:
        "io.quarkus.arc":
          min-level: TRACE
          level: TRACE
```
