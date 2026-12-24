local clusters = require "st.zigbee.zcl.clusters"
local battery_defaults = require "st.zigbee.defaults.battery_defaults"
local device_management = require "st.zigbee.device_management"
local Thermostat = clusters.Thermostat
local PowerConfiguration = clusters.PowerConfiguration

local DANFOSS_THERMOSTAT_FINGERPRINTS = {
  { mfr = "Danfoss", model = "eTRV0100" },
  { mfr = "Danfoss", model = "eTRV0101" },
  { mfr = "Danfoss", model = "eTRV0103" }
}

local is_danfoss_thermostat = function(opts, driver, device)
  for _, fingerprint in ipairs(DANFOSS_THERMOSTAT_FINGERPRINTS) do
    if device:get_manufacturer() == fingerprint.mfr and device:get_model() == fingerprint.model then
      return true
    end
  end
  return false
end

-- Bind the clusters to the hub and set up attribute reporting.
-- Without the Thermostat binding and LocalTemperature reporting, temperature
-- and setpoint updates depend on whatever the TRV happens to have stored, which
-- is unreliable (e.g. devices that originally joined as a generic "zigbee-thing").
local function configure_reporting(driver, device)
  local hub_eui = driver.environment_info.hub_zigbee_eui

  -- Battery: report every 30s-6h, or when voltage changes by 0.1V
  device:send(device_management.build_bind_request(device, PowerConfiguration.ID, hub_eui))
  device:send(PowerConfiguration.attributes.BatteryVoltage:configure_reporting(device, 30, 21600, 1))

  -- Temperature: report every 30s-1h, or when it changes by 0.1°C
  -- Heating setpoint: report every 1s-1h, or when it changes by 0.5°C (e.g. turned by hand)
  device:send(device_management.build_bind_request(device, Thermostat.ID, hub_eui))
  device:send(Thermostat.attributes.LocalTemperature:configure_reporting(device, 30, 3600, 10))
  device:send(Thermostat.attributes.OccupiedHeatingSetpoint:configure_reporting(device, 1, 3600, 50))
end

local function device_init(driver, device)
  battery_defaults.build_linear_voltage_init(2.4, 3.2)(driver, device)
  -- doConfigure only runs when a device is paired. Re-send the configuration on
  -- every init (driver update, hub restart) so already-paired devices get it too.
  configure_reporting(driver, device)
end

local function do_configure(driver, device)
  configure_reporting(driver, device)
end

local danfoss_thermostat = {
  NAME = "Danfoss Thermostat Handler",
  health_check = false,
  zigbee_handlers = {
    attr = {
      [PowerConfiguration.ID] = {
        [PowerConfiguration.attributes.BatteryVoltage.ID] = battery_defaults.battery_volt_attr_handler
      }
    }
  },
  lifecycle_handlers = {
    init = device_init,
    doConfigure = do_configure
  },
  can_handle = is_danfoss_thermostat
}

return danfoss_thermostat