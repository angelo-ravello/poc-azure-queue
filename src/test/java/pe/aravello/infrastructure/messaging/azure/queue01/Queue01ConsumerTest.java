package pe.aravello.infrastructure.messaging.azure.queue01;

import org.junit.jupiter.api.Test;
import pe.aravello.application.port.in.ProcessMessageUseCase;
import pe.aravello.domain.model.MessageContext;

import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;

class Queue01ConsumerTest {

    private static final MessageContext CONTEXT = new MessageContext("m-1", "c-1", 1, null, "row");

    private final ProcessMessageUseCase useCase = mock(ProcessMessageUseCase.class);
    private final Queue01Consumer consumer =
            new Queue01Consumer(mock(Queue01Client.class), mock(Queue01ConsumerProperties.class), useCase);

    @Test
    void delegatesTheMessageToTheUseCase() {
        consumer.process(CONTEXT);

        verify(useCase).process(CONTEXT);
    }

    @Test
    void useCaseFailureReachesTheBaseSoTheMessageIsLeftInTheQueue() {
        doThrow(new IllegalStateException("boom")).when(useCase).process(CONTEXT);

        assertThrows(IllegalStateException.class, () -> consumer.process(CONTEXT));
    }
}
