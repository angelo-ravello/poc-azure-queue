package pe.aravello.infrastructure.config;

import io.smallrye.config.ConfigMapping;
import io.smallrye.config.WithDefault;

/** Worker-wide settings. Queue consumer tuning lives with each queue, under its {@code consumer} block. */
@ConfigMapping(prefix = "app.worker")
public interface WorkerConfig {

    /**
     * Deliveries a message gets. A failure on the last one sends the original text to queue02
     * (failed messages) instead of waiting for another redelivery.
     */
    @WithDefault("5")
    int maxDeliveryAttempts();
}
