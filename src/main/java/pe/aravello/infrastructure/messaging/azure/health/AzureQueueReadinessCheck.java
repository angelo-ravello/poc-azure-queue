package pe.aravello.infrastructure.messaging.azure.health;

import io.quarkus.arc.All;
import io.quarkus.arc.profile.UnlessBuildProfile;
import jakarta.enterprise.context.ApplicationScoped;
import org.eclipse.microprofile.health.HealthCheck;
import org.eclipse.microprofile.health.HealthCheckResponse;
import org.eclipse.microprofile.health.HealthCheckResponseBuilder;
import org.eclipse.microprofile.health.Readiness;
import pe.aravello.infrastructure.messaging.azure.consumer.AzureQueueConsumer;
import pe.aravello.infrastructure.messaging.azure.consumer.PollerStatus;
import pe.aravello.infrastructure.messaging.mock.MockQueueProfile;

import java.util.List;

/**
 * Up once every Azure consumer is running and its latest receive reached its queue.
 *
 * <p>The pod gets no traffic through a Service, so readiness does not route anything. It gates
 * rolling updates instead: a release with a wrong connection string or queue name never becomes
 * ready, and the rollout stops before the old pods are replaced.
 */
@Readiness
@ApplicationScoped
@UnlessBuildProfile(MockQueueProfile.NAME)
public class AzureQueueReadinessCheck implements HealthCheck {

    static final String NAME = "queue-consumer";

    private final List<AzureQueueConsumer> consumers;

    // Written by hand: Lombok does not copy the @All qualifier to the generated constructor.
    public AzureQueueReadinessCheck(@All List<AzureQueueConsumer> consumers) {
        this.consumers = consumers;
    }

    @Override
    public HealthCheckResponse call() {
        HealthCheckResponseBuilder response = HealthCheckResponse.named(NAME);
        boolean allUp = true;
        for (AzureQueueConsumer consumer : consumers) {
            PollerStatus status = consumer.status();
            allUp &= status.running() && status.lastReceiveSucceeded();
            String queue = consumer.queueName();
            response.withData(queue + ".running", status.running())
                    .withData(queue + ".lastReceiveSucceeded", status.lastReceiveSucceeded());
        }
        return response.status(allUp).build();
    }
}
