import math
import RPi.GPIO as GPIO
from time import sleep
import spidev


ARM_RESET_PIN = 19  # Pin 4 of the connector = BCM19 = GPIO[1]
PI = 3.14159265358979323846


class Configuration():
    def __init__(self, arm_reset_pin):
        self.MyARM_ResetPin = arm_reset_pin
        self.MySPI_FPGA = None  # Is configured with initialise_SPI

    def initialise_SPI(self):
        # Initialize the SPI device for communication with the FPGA
        self.MySPI_FPGA = spidev.SpiDev()
        self.MySPI_FPGA.open(0, 0)  # Open SPI bus
        self.MySPI_FPGA.max_speed_hz = 500000  # Set SPI communication speed

    def config_gpio(self):
        # Configure GPIO settings
        GPIO.setmode(GPIO.BCM)
        GPIO.setwarnings(False)
        GPIO.setup(self.MyARM_ResetPin, GPIO.OUT)

    def setup(self):
        self.initialise_SPI()
        self.config_gpio()

    def reset_FPGA(self, sleep_duration_1=0.1, sleep_duration_2=0.1):
        GPIO.output(self.MyARM_ResetPin, GPIO.HIGH)
        sleep(sleep_duration_1)
        GPIO.output(self.MyARM_ResetPin, GPIO.LOW)
        sleep(sleep_duration_2)

    def write_spi(self, bytes_w, sleep_duration=0.05):
        # bytes_w is a list of 5 bytes:
        # bytes_w[0] : offset (4 bits) with base 0x0400 (R/W bit forced to 1 for write)
        # bytes_w[1:5] : 32-bit data to write (MSB first)
        first_byte = 0x80 | bytes_w[0]
        ToSPI = [first_byte] + bytes_w[1:5]
        raw = (
            bytes_w[1] << 24 |
            bytes_w[2] << 16 |
            bytes_w[3] << 8 |
            bytes_w[4] 
        )
        print(f"(without address) Sent to FPGA via SPI : {raw:32b}")
        FromSPI = self.MySPI_FPGA.xfer2(ToSPI)
        sleep(sleep_duration)
        return FromSPI

    def read_spi(self, address):
        # address : offset (4 bits) with base 0x0400, e.g. 0x00..0x03
        ToSPI = [address] + [0x00] * 4
        FromSPI = self.MySPI_FPGA.xfer2(ToSPI)
        return FromSPI


class Run():
    def __init__(self, config: Configuration):
        self.config = config
        self.K_CIRCULAR = 0.607252935009
        # MODES
        self.ROTATION = 0x00
        self.VECTORING = 0x01
        # COORDINATE SYSTEMS
        self.CIRCULAR = 0x01
        # NUMBER FORMAT: Q7.24 signed fixed-point
        self.NUMBER_FORMAT = 24
        # TOLERANCE FOR TESTS
        self.TOL = 10**(-4)

    def fixed_point_to_float(self, spi_bytes):
        raw = (spi_bytes[1] << 24) | (spi_bytes[2] << 16) | (spi_bytes[3] << 8) | spi_bytes[4]
        if raw >= 0x80000000:
            raw -= 0x100000000  # Handle 2's complement
        return raw / (2**self.NUMBER_FORMAT)

    def bytes_to_uint32(self, spi_bytes):
        return (spi_bytes[1] << 24) | (spi_bytes[2] << 16) | (spi_bytes[3] << 8) | spi_bytes[4]

    def float_to_fixed_point(self, number):
        scaled = int(round(number * (2**self.NUMBER_FORMAT)))
        raw = scaled & 0xFFFFFFFF
        return [
            (raw >> 24) & 0xFF,
            (raw >> 16) & 0xFF,
            (raw >> 8) & 0xFF,
            raw & 0xFF
        ]

    def convert_to_radian(self, angle):
        return angle * PI / 180.0

    def convert_from_radian(self, angle):
        return angle * 180.0 / PI

    def packet_coord_syst_mode(self, coord_syst, mode):
        # Write coord_syst (bits 31:24) and mode (bits 23:16, bit 16 = mode) at 0x400
        return [0x80, coord_syst, mode, 0x00, 0x00]

    def run_operation(self, mode, coord_syst, x, y, z):
        """
        Send one operation to SPI (0x400..0x40C), reset FPGA to trigger CPU_only.s,
        then read back x_out, y_out, z_out and cycle_counter from SPI (0x400..0x40C).
        """
        packets = [
            self.packet_coord_syst_mode(coord_syst, mode),
            [0x81] + self.float_to_fixed_point(x),
            [0x82] + self.float_to_fixed_point(y),
            [0x83] + self.float_to_fixed_point(z),
        ]

        for packet in packets:
            self.config.write_spi(packet, 0.05)

        self.config.reset_FPGA(0.05, 0.1)

        raw_x = self.config.read_spi(0x00)
        raw_y = self.config.read_spi(0x01)
        raw_z = self.config.read_spi(0x02)
        raw_cycles = self.config.read_spi(0x03)

        return {
            "x": self.fixed_point_to_float(raw_x),
            "y": self.fixed_point_to_float(raw_y),
            "z": self.fixed_point_to_float(raw_z),
            "cycle_counter": self.bytes_to_uint32(raw_cycles),
        }

    def cosine_and_sine(self, angle_deg):
        """
        Circular rotation mode (no preprocessing: |angle_deg| <= 90°).
        """
        angle_rad = self.convert_to_radian(angle_deg)
        return self.run_operation(self.ROTATION, self.CIRCULAR, self.K_CIRCULAR, 0.0, angle_rad)

    def arctangent(self, num, denum):
        """
        Circular vectoring mode (no preprocessing: denum > 0).
        Computes arctan(num / denum).
        """
        res = self.run_operation(self.VECTORING, self.CIRCULAR, denum, num, 0.0)
        res["angle_deg"] = self.convert_from_radian(res["z"])
        return res


def main():
    # ---- Setup ----
    config = Configuration(ARM_RESET_PIN)
    config.setup()
    run_pgm = Run(config)

    rot_cycles = []
    vec_cycles = []

    # ==========================================================
    # 1. CIRCULAR ROTATION MODE : cos(angle) and sin(angle)
    #    Valid range without quadrant preprocessing: [-90°, 90°]
    # ==========================================================
    print("==========================================================")
    print("  CPU-ONLY CORDIC : CIRCULAR ROTATION (cos & sin)")
    print("==========================================================")

    angles = [30, 0, 45, -45, 60, -30]
    for angle in angles:
        res = run_pgm.cosine_and_sine(angle)
        exp_cos = math.cos(math.radians(angle))
        exp_sin = math.sin(math.radians(angle))
        rot_cycles.append(res["cycle_counter"])

        print(f"----- Cosine and sine of {angle}° -----")
        print(f"Cycles : {res['cycle_counter']}")
        if abs(res["x"] - exp_cos) >= run_pgm.TOL:
            print("!!!!!!!!!!!!!!!!! DIFFERENT RESULTS (cos) !!!!!!!!!!!!!!!!!")
        print(f"cos({angle}°) = {res['x']:.6f} (expected : {exp_cos:.6f})")
        if abs(res["y"] - exp_sin) >= run_pgm.TOL:
            print("!!!!!!!!!!!!!!!!! DIFFERENT RESULTS (sin) !!!!!!!!!!!!!!!!!")
        print(f"sin({angle}°) = {res['y']:.6f} (expected : {exp_sin:.6f})")
        print(f"Final z value : {res['z']:.6f}")

    # ==========================================================
    # 2. CIRCULAR VECTORING MODE : arctan(y / x)
    #    Valid range without preprocessing: x > 0
    # ==========================================================
    print("\n==========================================================")
    print("  CPU-ONLY CORDIC : CIRCULAR VECTORING (arctan(y/x))")
    print("==========================================================")

    vec_tests = [
        (1.0, 1.0),      # 45°
        (-1.0, 1.0),     # -45°
        (-0.25, 0.5),    # -26.565051°
        (0.5, 1.0),      # 26.565051°
        (2.0, 1.0),      # 63.434949°
        (0.0, 1.0),      # 0°
    ]

    for y_in, x_in in vec_tests:
        res = run_pgm.arctangent(y_in, x_in)
        exp_deg = math.degrees(math.atan2(y_in, x_in))
        vec_cycles.append(res["cycle_counter"])

        print(f"----- Arctangent of {y_in} / {x_in} -----")
        print(f"Cycles : {res['cycle_counter']}")
        if abs(res["angle_deg"] - exp_deg) >= 0.01:  # ~1e-4 rad ≈ 0.0057°
            print("!!!!!!!!!!!!!!!!! DIFFERENT RESULTS (arctan) !!!!!!!!!!!!!!!!!")
        print(f"arctan({y_in}/{x_in}) = {res['angle_deg']:.6f}° (expected : {exp_deg:.6f}°)")
        print(f"Final y value : {res['y']:.6f}")

    # ==========================================================
    # Summary
    # ==========================================================
    print("\n==========================================================")
    print("  SUMMARY")
    print("==========================================================")
    print(f"Average cycles (Rotation)  : {sum(rot_cycles) / len(rot_cycles):.1f}")
    print(f"Average cycles (Vectoring) : {sum(vec_cycles) / len(vec_cycles):.1f}")

    # ---- Final reset ----
    config.reset_FPGA(0.1, 0.0)


if __name__ == "__main__":
    main()
