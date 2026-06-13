package app.clipflow.push;

import app.clipflow.common.ApiException;
import app.clipflow.device.Device;
import app.clipflow.device.DeviceRepository;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.UUID;

@RestController
@RequestMapping("/api/v1/devices")
public class PushTokenController {

    private final DeviceRepository deviceRepository;

    public PushTokenController(DeviceRepository deviceRepository) {
        this.deviceRepository = deviceRepository;
    }

    @PutMapping("/{deviceId}/push-token")
    public void putPushToken(@AuthenticationPrincipal UUID accountId,
                              @PathVariable UUID deviceId,
                              @Valid @RequestBody PushTokenRequest req) {
        Device device = deviceRepository.findByIdAndAccountId(deviceId, accountId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "device_not_found", "Device not found"));
        device.setPushToken(req.token());
        device.setPushPlatform(req.platform());
        deviceRepository.save(device);
    }
}
