package app.clipflow.device;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

public interface DeviceRepository extends JpaRepository<Device, UUID> {
    List<Device> findAllByAccountId(UUID accountId);
    long countByAccountId(UUID accountId);
    Optional<Device> findByIdAndAccountId(UUID id, UUID accountId);
    boolean existsByIdAndAccountId(UUID id, UUID accountId);
}
