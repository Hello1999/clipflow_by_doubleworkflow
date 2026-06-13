package app.clipflow.relay;

import app.clipflow.filechunk.FileChunkRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.time.OffsetDateTime;

@Component
public class ExpiredMessageCleaner {

    private static final Logger log = LoggerFactory.getLogger(ExpiredMessageCleaner.class);

    private final RelayMessageRepository relayMessageRepo;
    private final FileChunkRepository fileChunkRepo;

    public ExpiredMessageCleaner(RelayMessageRepository relayMessageRepo,
                                  FileChunkRepository fileChunkRepo) {
        this.relayMessageRepo = relayMessageRepo;
        this.fileChunkRepo = fileChunkRepo;
    }

    @Scheduled(fixedRate = 3_600_000)
    public void cleanExpired() {
        OffsetDateTime now = OffsetDateTime.now();
        int msgs = relayMessageRepo.deleteExpired(now);
        int chunks = fileChunkRepo.deleteExpired(now);
        if (msgs > 0 || chunks > 0) {
            log.info("Cleaned expired: {} relay messages, {} file chunks", msgs, chunks);
        }
    }
}
