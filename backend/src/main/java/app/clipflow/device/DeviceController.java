package app.clipflow.device;

import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.UUID;

@RestController
@RequestMapping("/api/v1/devices")
public class DeviceController {

    private final DeviceService service;

    public DeviceController(DeviceService service) {
        this.service = service;
    }

    @PostMapping
    public Device register(@AuthenticationPrincipal UUID accountId,
                           @Valid @RequestBody DeviceRequest req) {
        return service.register(accountId, req);
    }

    @GetMapping
    public List<Device> list(@AuthenticationPrincipal UUID accountId) {
        return service.list(accountId);
    }

    @DeleteMapping("/{deviceId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@AuthenticationPrincipal UUID accountId,
                       @PathVariable UUID deviceId) {
        service.delete(accountId, deviceId);
    }
}
