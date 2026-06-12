package app.clipflow.common.config;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.stereotype.Component;

@Component
@ConfigurationProperties(prefix = "clipflow.device")
public class DeviceProperties {
    private int maxFree;
    private int maxPro;

    public int getMaxFree() { return maxFree; }
    public void setMaxFree(int maxFree) { this.maxFree = maxFree; }
    public int getMaxPro() { return maxPro; }
    public void setMaxPro(int maxPro) { this.maxPro = maxPro; }
}
