package app.clipflow.filechunk;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.transaction.annotation.Transactional;

import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;

public interface FileChunkRepository extends JpaRepository<FileChunk, UUID> {

    List<FileChunk> findByTransferIdAndToDeviceIdOrderByChunkIndexAsc(
            String transferId, String toDeviceId);

    @Transactional
    @Modifying
    @Query("DELETE FROM FileChunk c WHERE c.expiresAt <= :now")
    int deleteExpired(OffsetDateTime now);
}
