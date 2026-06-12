package app.clipflow.escrow;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.UUID;

public interface GroupKeyEscrowRepository extends JpaRepository<GroupKeyEscrow, UUID> {}
