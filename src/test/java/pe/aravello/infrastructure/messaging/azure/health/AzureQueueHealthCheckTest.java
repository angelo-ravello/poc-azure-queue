package pe.aravello.infrastructure.messaging.azure.health;

import org.eclipse.microprofile.health.HealthCheckResponse;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import pe.aravello.infrastructure.messaging.azure.consumer.AzureQueueConsumer;
import pe.aravello.infrastructure.messaging.azure.consumer.PollerStatus;

import java.time.Duration;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

class AzureQueueHealthCheckTest {

    private static final Duration STALL_TIMEOUT = Duration.ofMinutes(5);

    @ParameterizedTest(name = "running={0}, alive={1}, sinceLastPoll={2}s, receiveOk={3} -> {4}")
    @CsvSource({
            // Healthy, including while Azure is unreachable: a restart would not fix an outage.
            "true,  true,  1,   true,  UP",
            "true,  true,  1,   false, UP",
            "true,  true,  300, true,  UP",
            // Restarting helps: the poller died or stopped polling.
            "true,  false, 1,   true,  DOWN",
            "true,  true,  301, true,  DOWN",
            // Not started yet, or draining on shutdown.
            "false, false, 999, false, UP",
    })
    void liveness(boolean running, boolean alive, long secondsSinceLastPoll, boolean receiveOk,
                  HealthCheckResponse.Status expected) {
        AzureQueueConsumer consumer = consumer("queue01", STALL_TIMEOUT,
                new PollerStatus(running, alive, Duration.ofSeconds(secondsSinceLastPoll), receiveOk));

        HealthCheckResponse response = new AzureQueueLivenessCheck(List.of(consumer)).call();

        assertEquals(expected, response.getStatus());
        assertEquals(AzureQueueLivenessCheck.NAME, response.getName());
    }

    @ParameterizedTest(name = "running={0}, receiveOk={1} -> {2}")
    @CsvSource({
            "true,  true,  UP",
            "true,  false, DOWN",
            "false, true,  DOWN",
            "false, false, DOWN",
    })
    void readiness(boolean running, boolean receiveOk, HealthCheckResponse.Status expected) {
        AzureQueueConsumer consumer = consumer("queue01", STALL_TIMEOUT, new PollerStatus(running, true, Duration.ZERO, receiveOk));

        HealthCheckResponse response = new AzureQueueReadinessCheck(List.of(consumer)).call();

        assertEquals(expected, response.getStatus());
        assertEquals(AzureQueueReadinessCheck.NAME, response.getName());
    }

    @Test
    void livenessExposesPollerDetailsPerQueue() {
        AzureQueueConsumer consumer = consumer("queue01", STALL_TIMEOUT, new PollerStatus(true, true, Duration.ofSeconds(7), true));

        HealthCheckResponse response = new AzureQueueLivenessCheck(List.of(consumer)).call();

        assertEquals(7L, response.getData().orElseThrow().get("queue01.secondsSinceLastPoll"));
    }

    @Test
    void readinessExposesTheQueueName() {
        AzureQueueConsumer consumer = consumer("queue01", STALL_TIMEOUT, new PollerStatus(true, true, Duration.ZERO, true));

        HealthCheckResponse response = new AzureQueueReadinessCheck(List.of(consumer)).call();

        assertEquals(true, response.getData().orElseThrow().get("queue01.lastReceiveSucceeded"));
    }

    @Test
    void livenessUsesEachConsumersOwnStallTimeout() {
        PollerStatus tenMinutesSilent = new PollerStatus(true, true, Duration.ofMinutes(10), true);
        AzureQueueConsumer patient = consumer("queue01", Duration.ofMinutes(15), tenMinutesSilent);
        AzureQueueConsumer strict = consumer("queue03", Duration.ofMinutes(5), tenMinutesSilent);

        assertEquals(HealthCheckResponse.Status.UP, new AzureQueueLivenessCheck(List.of(patient)).call().getStatus());
        assertEquals(HealthCheckResponse.Status.DOWN, new AzureQueueLivenessCheck(List.of(patient, strict)).call().getStatus());
    }

    @Test
    void readinessIsDownWhenAnyConsumerIsDown() {
        AzureQueueConsumer healthy = consumer("queue01", STALL_TIMEOUT, new PollerStatus(true, true, Duration.ZERO, true));
        AzureQueueConsumer failing = consumer("queue03", STALL_TIMEOUT, new PollerStatus(true, true, Duration.ZERO, false));

        HealthCheckResponse response = new AzureQueueReadinessCheck(List.of(healthy, failing)).call();

        assertEquals(HealthCheckResponse.Status.DOWN, response.getStatus());
        assertEquals(false, response.getData().orElseThrow().get("queue03.lastReceiveSucceeded"));
    }

    @Test
    void checksAreUpWithoutConsumers() {
        assertEquals(HealthCheckResponse.Status.UP, new AzureQueueLivenessCheck(List.of()).call().getStatus());
        assertEquals(HealthCheckResponse.Status.UP, new AzureQueueReadinessCheck(List.of()).call().getStatus());
    }

    private static AzureQueueConsumer consumer(String queue, Duration stallTimeout, PollerStatus status) {
        AzureQueueConsumer consumer = mock(AzureQueueConsumer.class);
        when(consumer.queueName()).thenReturn(queue);
        when(consumer.pollerStallTimeout()).thenReturn(stallTimeout);
        when(consumer.status()).thenReturn(status);
        return consumer;
    }
}
