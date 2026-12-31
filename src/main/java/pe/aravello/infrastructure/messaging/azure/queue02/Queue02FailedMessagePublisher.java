package pe.aravello.infrastructure.messaging.azure.queue02;

import io.quarkus.arc.profile.UnlessBuildProfile;
import jakarta.inject.Singleton;
import pe.aravello.application.port.out.FailedMessagePublisher;
import pe.aravello.domain.model.MessageContext;
import pe.aravello.infrastructure.messaging.azure.publisher.AzureQueuePublisher;
import pe.aravello.infrastructure.messaging.mock.MockQueueProfile;

/** Stores failed messages in queue02 with their original text, byte for byte. */
@Singleton
@UnlessBuildProfile(MockQueueProfile.NAME)
public class Queue02FailedMessagePublisher extends AzureQueuePublisher implements FailedMessagePublisher {

    public Queue02FailedMessagePublisher(Queue02Client queue02Client) {
        super(queue02Client, "Failed message");
    }

    @Override
    public void publish(MessageContext source) {
        send(source.payload());
    }
}
