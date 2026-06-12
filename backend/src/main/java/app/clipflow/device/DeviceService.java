package app.clipflow.device;

import app.clipflow.account.AccountRepository;
import app.clipflow.common.ApiException;
import app.clipflow.common.config.DeviceProperties;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

import java.util.List;
import java.util.UUID;

@Service
public class DeviceService {

    private final DeviceRepository repo;
    private final AccountRepository accountRepo;
    private final DeviceProperties props;

    public DeviceService(DeviceRepository repo, AccountRepository accountRepo, DeviceProperties props) {
        this.repo = repo;
        this.accountRepo = accountRepo;
        this.props = props;
    }

    public Device register(UUID accountId, DeviceRequest req) {
        boolean isPro = accountRepo.findById(accountId)
                .map(a -> a.isPro()).orElse(false);
        int limit = isPro ? props.getMaxPro() : props.getMaxFree();
        if (repo.countByAccountId(accountId) >= limit) {
            throw new ApiException(HttpStatus.FORBIDDEN, "device_limit_reached",
                    "Device limit reached. Upgrade to Pro for more devices.");
        }
        Device device = new Device();
        device.setAccountId(accountId);
        device.setName(req.name());
        device.setPlatform(req.platform());
        device.setPublicKey(req.publicKey());
        return repo.save(device);
    }

    public List<Device> list(UUID accountId) {
        return repo.findAllByAccountId(accountId);
    }

    public void delete(UUID accountId, UUID deviceId) {
        Device device = repo.findByIdAndAccountId(deviceId, accountId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "device_not_found", "Device not found"));
        repo.delete(device);
    }
}
