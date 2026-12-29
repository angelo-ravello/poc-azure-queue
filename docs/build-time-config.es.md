# Configuración de build: con qué valores se compila el jar

> Versión en inglés: [build-time-config.md](build-time-config.md)

La mayoría de las propiedades de Quarkus se leen cuando la app arranca. Algunas se **fijan en tiempo de build**: Quarkus las lee durante `mvn package` y las graba en `target/quarkus-app`. Cambiarlas después, con una variable de entorno en el pod, no tiene efecto. Este documento muestra cómo ver con qué valores de build se compiló un jar y cómo funcionan los niveles de log por debajo de `DEBUG`, la principal trampa de build.

## 1. Ver los valores de build de una compilación

Pasa `quarkus.config-tracking.enabled=true` al build. Quarkus escribe cada propiedad de build que leyó, con su valor final, en `.quarkus/quarkus-prod-config-dump` (`prod` es el perfil de build de `mvn package`):

```shell
mvn clean package -DskipTests -Dquarkus.config-tracking.enabled=true
grep "log" .quarkus/quarkus-prod-config-dump
```

En cmd, usa `findstr` en lugar de `grep`:

```bat
mvn clean package -DskipTests -Dquarkus.config-tracking.enabled=true
findstr "log" .quarkus\quarkus-prod-config-dump
```

Ejemplo de salida de un build por defecto:

```properties
quarkus.log.min-level=DEBUG
```

El archivo lista solo propiedades de build, unas 200. Las propiedades de runtime (`app.*`, `quarkus.log.category.*.level`, URLs, secretos) no aparecen, así que se puede leer y compartir sin riesgo. Cada build lo sobrescribe y git lo ignora.

## 2. Niveles de log: `min-level` (build) y `level` (runtime)

Cada categoría de log tiene dos propiedades:

| Propiedad                                                             | Cuándo se lee | Qué hace                                                                           |
| --------------------------------------------------------------------- | ------------- | ---------------------------------------------------------------------------------- |
| `quarkus.log.category."<name>".min-level` (y `quarkus.log.min-level`) | En el build   | Nivel más bajo que el jar podrá registrar para esa categoría. Por defecto `DEBUG`. |
| `quarkus.log.category."<name>".level` (y `quarkus.log.level`)         | En runtime    | Nivel que realmente se registra. Puede cambiar por ambiente sin recompilar.        |

Un mensaje se registra solo si pasa los dos. Si pides `TRACE` en runtime a un jar compilado con el `min-level` por defecto, se registra como mucho `DEBUG`, y Quarkus avisa al arrancar:

```text
WARN  [io.qu.ru.lo.LoggingSetupRecorder] Log level TRACE for category 'io.quarkus.arc' set below minimum logging level DEBUG, promoting it to DEBUG. Set the build time configuration property 'quarkus.log.category."io.quarkus.arc".min-level' to 'TRACE' to avoid this warning
```

### Obtener `TRACE` para una categoría

Baja el mínimo en el build y luego elige el nivel en runtime. Compila con el mínimo fijado por una variable de entorno (la categoría `io.quarkus.arc` es el ejemplo; las comillas y los puntos del nombre se convierten en `__` y `_`):

```shell
QUARKUS_LOG_CATEGORY__IO_QUARKUS_ARC__MIN_LEVEL=TRACE mvn clean package -DskipTests -Dquarkus.config-tracking.enabled=true
```

```bat
set QUARKUS_LOG_CATEGORY__IO_QUARKUS_ARC__MIN_LEVEL=TRACE&& mvn clean package -DskipTests -Dquarkus.config-tracking.enabled=true
```

En cmd, no escribas un espacio antes de `&&`: el espacio pasa a formar parte del valor.

El dump lo confirma:

```properties
quarkus.log.category."io.quarkus.arc".min-level=TRACE
```

Después activa `TRACE` solo donde lo quieras, en runtime; por ejemplo, en el pod del ambiente de desarrollo:

```shell
QUARKUS_LOG_CATEGORY__IO_QUARKUS_ARC__LEVEL=TRACE java -jar target/quarkus-app/quarkus-run.jar
```

Sin esa variable de runtime, el mismo jar no registra ninguna línea `TRACE`: `min-level` solo permite `TRACE`, no lo activa.

### ¿Un `min-level` más bajo afecta el rendimiento?

`min-level` forma parte del jar: volver el `level` de runtime a `INFO` no lo deshace; solo un nuevo build lo hace. En un **build JVM** (este proyecto), `min-level` solo pone un tope al nivel de runtime: cada llamada de log hace la misma verificación de nivel en runtime en ambos casos, así que `min-level=TRACE` con `level=INFO` en runtime cuesta lo mismo que el valor por defecto. La optimización de build existe solo en **builds nativos** (GraalVM): ahí Quarkus genera código que convierte `isTraceEnabled()` y verificaciones similares por debajo de `min-level` en la constante `false`, y el compilador elimina esas llamadas de log del binario. Ese paso (`LoggingResourceProcessor.setUpMinLevelLogging`) solo corre cuando el build es nativo, y por eso `min-level` debe conocerse en el build.

La regla que importa para las pruebas de carga: **prueba el mismo artefacto que despliegas**. Si producción se compila con el `min-level` por defecto, ejecuta las pruebas de carga sobre un jar compilado igual.

## 3. Un artefacto o uno por ambiente

Prefiere **un solo jar para todos los ambientes**, con diferencias solo en variables de runtime. Compilar un jar distinto por ambiente significa que certificación y las pruebas de carga miden un artefacto que nunca llega a producción.

Dos formas de aplicarlo a las propiedades de build:

1. **El mismo valor de build en todos lados** (recomendado cuando el costo es aceptable). Pon el `min-level` en `application.yml` para las categorías que podrías necesitar trazar, y activa `TRACE` solo con la variable de `level` en runtime en los ambientes que lo necesiten:

   ```yaml
   quarkus:
     log:
       category:
         "io.quarkus.arc":
           min-level: TRACE
   ```

2. **Builds distintos** (solo cuando el jar debe ser diferente). El job de CI de cada ambiente define la variable de build antes de `mvn package`, como en la sección 2. Guarda el dump de configuración de cada build como artefacto del pipeline, para que quede claro con qué se compiló cada jar.

Solo para `mvn quarkus:dev` basta una entrada `%dev`, ya que el modo dev compila con el perfil `dev` y nunca produce el jar que se despliega:

```yaml
"%dev":
  quarkus:
    log:
      category:
        "io.quarkus.arc":
          min-level: TRACE
          level: TRACE
```
