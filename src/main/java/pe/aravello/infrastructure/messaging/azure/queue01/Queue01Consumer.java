package pe.aravello.infrastructure.messaging.azure.queue01;

import io.quarkus.arc.profile.UnlessBuildProfile;
import jakarta.inject.Singleton;
import pe.aravello.application.port.in.ProcessMessageUseCase;
import pe.aravello.domain.model.MessageContext;
import pe.aravello.infrastructure.messaging.azure.consumer.AzureQueueConsumer;
import pe.aravello.infrastructure.messaging.mock.MockQueueProfile;

/** Consumes queue01 and hands each message to the use case, which owns the retry policy. */
@Singleton
@UnlessBuildProfile(MockQueueProfile.NAME)
public class Queue01Consumer extends AzureQueueConsumer {

    private final ProcessMessageUseCase processMessageUseCase;

    public Queue01Consumer(Queue01Client queueClient, Queue01ConsumerProperties properties,
                           ProcessMessageUseCase processMessageUseCase) {
        super(queueClient, properties);
        this.processMessageUseCase = processMessageUseCase;
    }

    @Override
    protected void process(MessageContext context) {
        processMessageUseCase.process(context);
    }
}
