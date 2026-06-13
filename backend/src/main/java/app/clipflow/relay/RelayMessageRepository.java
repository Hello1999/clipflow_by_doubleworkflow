package app.clipflow.relay;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.transaction.annotation.Transactional;

import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;

public interface RelayMessageRepository extends JpaRepository<RelayMessage, UUID> {

    List<RelayMessage> findByToDeviceIdAndExpiresAtAfterOrderByCreatedAtAsc(
            String toDeviceId, OffsetDateTime now);

    @Transactional
    @Modifying
    @Query("DELETE FROM RelayMessage m WHERE m.expiresAt <= :now")
    int deleteExpired(OffsetDateTime now);
}
