package pe.aravello.infrastructure.messaging.azure.health;

import io.quarkus.arc.All;
import io.quarkus.arc.profile.UnlessBuildProfile;
import jakarta.enterprise.context.ApplicationScoped;
import org.eclipse.microprofile.health.HealthCheck;
import org.eclipse.microprofile.health.HealthCheckResponse;
import org.eclipse.microprofile.health.HealthCheckResponseBuilder;
import org.eclipse.microprofile.health.Liveness;
import pe.aravello.infrastructure.messaging.azure.consumer.AzureQueueConsumer;
import pe.aravello.infrastructure.messaging.azure.consumer.PollerStatus;
import pe.aravello.infrastructure.messaging.mock.MockQueueProfile;

import java.util.List;

/**
 * Fails only when restarting the pod would help: a consumer's poller thread died, or it has not
 * finished a poll within that consumer's {@code poller-stall-timeout}. Covers every Azure consumer.
 *
 * <p>Receive failures do not count. If Azure is down, every replica would fail together and
 * restarting them would not fix it; that case is reported by {@link AzureQueueReadinessCheck}.
 */
@Liveness
@ApplicationScoped
@UnlessBuildProfile(MockQueueProfile.NAME)
public class AzureQueueLivenessCheck implements HealthCheck {

    static final String NAME = "queue-poller";

    private final List<AzureQueueConsumer> consumers;

    // Written by hand: Lombok does not copy the @All qualifier to the generated constructor.
    public AzureQueueLivenessCheck(@All List<AzureQueueConsumer> consumers) {
        this.consumers = consumers;
    }

    @Override
    public HealthCheckResponse call() {
        HealthCheckResponseBuilder response = HealthCheckResponse.named(NAME);
        boolean allUp = true;
        for (AzureQueueConsumer consumer : consumers) {
            PollerStatus status = consumer.status();
            // Before start and while draining on shutdown there is nothing to restart.
            boolean stalled = status.sinceLastPoll().compareTo(consumer.pollerStallTimeout()) > 0;
            boolean up = !status.running() || (status.pollerAlive() && !stalled);
            allUp &= up;
            String queue = consumer.queueName();
            response.withData(queue + ".running", status.running())
                    .withData(queue + ".pollerAlive", status.pollerAlive())
                    .withData(queue + ".secondsSinceLastPoll", status.sinceLastPoll().toSeconds());
        }
        return response.status(allUp).build();
    }
}
