package pe.aravello.infrastructure.messaging.azure.consumer;

import io.smallrye.config.WithDefault;

import java.time.Duration;

/**
 * Tuning of one queue consumer. Not a mapping by itself: each consumed queue declares a
 * {@code @ConfigMapping} sub-interface with its own prefix. Defaults are sized for a pod with 2 CPUs
 * and 1.5 GiB of RAM whose work is I/O bound (one REST call and one queue write per message).
 */
public interface AzureConsumerProperties {

    /** Maximum messages processed in parallel by this instance. */
    @WithDefault("16")
    int concurrency();

    /** Maximum messages fetched per receive call. Azure caps this at 32. */
    @WithDefault("16")
    int batchSize();

    /** How long a received message stays hidden from other instances. Must exceed worst-case processing time. */
    @WithDefault("60s")
    Duration visibilityTimeout();

    /** Pause between polls when the queue is empty or a receive fails. */
    @WithDefault("2s")
    Duration emptyQueueBackoff();

    /** Time given to in-flight messages to finish on shutdown. */
    @WithDefault("20s")
    Duration shutdownGracePeriod();

    /**
     * Liveness fails when the poller has not completed a poll for this long. Must exceed the longest
     * legitimate wait: the slowest receive, or a full set of in-flight messages finishing.
     */
    @WithDefault("5m")
    Duration pollerStallTimeout();
}
