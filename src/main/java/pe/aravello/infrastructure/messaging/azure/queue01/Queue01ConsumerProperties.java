package pe.aravello.infrastructure.messaging.azure.queue01;

import io.smallrye.config.ConfigMapping;
import pe.aravello.infrastructure.messaging.azure.consumer.AzureConsumerProperties;

@ConfigMapping(prefix = "app.azure.storage.queues.queue01.consumer")
public interface Queue01ConsumerProperties extends AzureConsumerProperties {
}
