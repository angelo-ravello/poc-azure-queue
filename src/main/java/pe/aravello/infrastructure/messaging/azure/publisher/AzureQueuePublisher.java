package pe.aravello.infrastructure.messaging.azure.publisher;

import lombok.extern.jbosslog.JBossLog;
import pe.aravello.domain.exception.MessageProcessingException;
import pe.aravello.infrastructure.messaging.azure.AzureQueueClient;

/**
 * Base for adapters that write to one Azure Storage Queue. It sends the payload, logs only the queue
 * and the new message id (never the content), and turns any SDK failure into a
 * {@link MessageProcessingException} so the use case treats it as a processing failure.
 *
 * <p>Subclasses must be {@code @Singleton}: this class has no no-args constructor, so it cannot be
 * proxied.
 */
@JBossLog
public abstract class AzureQueuePublisher {

    private final AzureQueueClient queueClient;
    private final String description;

    /** @param description what is stored, for the log line, for example {@code "Failed message"} */
    protected AzureQueuePublisher(AzureQueueClient queueClient, String description) {
        this.queueClient = queueClient;
        this.description = description;
    }

    /** @return the id Azure assigned to the new message */
    protected String send(String payload) {
        try {
            String messageId = queueClient.send(payload);
            log.infof("%s stored in queue %s as %s", description, queueClient.name(), messageId);
            return messageId;
        } catch (RuntimeException e) {
            throw new MessageProcessingException("Failed to store the message in queue " + queueClient.name(), e);
        }
    }
}
