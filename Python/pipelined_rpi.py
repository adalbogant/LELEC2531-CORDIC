import RPi.GPIO as GPIO  
from time import sleep  
import spidev 


ARM_RESET_PIN = 19 # Pin 4 of the connector = BCM19 = GPIO[1]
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

    def write_spi(self, bytes_w, sleep_duration=0.1):
        # bytes_w is a list of 5 packets expressed in hexadecimal
        # bytes_w[0] : offset (expressed on 4 bits) with base 0x0400, gives address where to write the data
        #               The "R/W" bit is initialised in this function
        # bytes_w[1:5] : data to write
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

    def read_spi(self, address):
        # address : offset (expressed on 4 bits) with base 0x0400, gives address where to read the data
                # Expressed as 0x0-
        ToSPI = [address] + [0x00]*4
        FromSPI = self.MySPI_FPGA.xfer2(ToSPI)
        return FromSPI

class Run():
    def __init__(self, config: Configuration):
        self.config = config
        self.K_CIRCULAR = 0.607252935009
        self.K_HYPERBOLIC = 1.205136358446
        # MODES
        self.ROTATION = 0x00
        self.VECTORING = 0x01
        # COORDINATE SYSTEMS
        self.CIRCULAR = 0x01
        self.LINEAR = 0x00
        self.HYPERBOLIC = 0x03
        # NUMBER FORMAT (fixed to Q7.24 in the lookup table; if this parameter is changed, the angle lookup table needs to be updated)
        self.NUMBER_FORMAT = 24
        # TOLERANCE FOR TESTS
        self.TOL = 10**(-4)
        self.TOL_HYPERBOLIC = 10**(-2)      # Lower tolerances, as hyperbolic converges slower

    def fixed_point_to_float(self, spi_bytes):
        raw = (spi_bytes[1] << 24) | (spi_bytes[2] << 16) | (spi_bytes[3] << 8) | spi_bytes[4]
        if raw >= 0x80000000:
            raw -= 0x100000000  # Handle 2's complement
        return raw / (2**self.NUMBER_FORMAT)

    def float_to_fixed_point(self, number):
        # Convert float to signed 32-bit integer
        scaled = int(round(number * (2**self.NUMBER_FORMAT)))

        # Convert to 32-bit two's complement
        raw = scaled & 0xFFFFFFFF

        # Extract the four bytes (MSB first)
        byte_value = [
            (raw >> 24) & 0xFF,
            (raw >> 16) & 0xFF,
            (raw >> 8) & 0xFF,
            raw & 0xFF
        ]

        return byte_value

    def convert_to_radian(self, angle):
        return angle * PI / 180

    def convert_from_radian(self, angle):
        return angle * 180 / PI

    def packet_coord_syst_mode(self, addr_offset, coord_syst, mode):
        # Return first packet: write coord_syst and mode at address 0x400
        # Mode is either 0x00 (rotation) or 0x01 (vectoring) (see attributes)
        # Coord_syst is either 0x01 (circular), 0x00 (linear), 
        return [0x80 + addr_offset, coord_syst, mode, 0x00, 0x00]


    def make_operation(self, op_num, mode, coord_syst, x, y, z):
        # Create a list of 4 packets (for config, x_in, y_in, z_in)
        # op_num is there for the offset address for the packets
        return [
            self.packet_coord_syst_mode(op_num * 4, coord_syst, mode),
            [0x81 + op_num * 4] + self.float_to_fixed_point(x),
            [0x82 + op_num * 4] + self.float_to_fixed_point(y),
            [0x83 + op_num * 4] + self.float_to_fixed_point(z)
        ]

    def make_operation_product(self, op_num, first, second):
            return self.make_operation(op_num, self.ROTATION, self.LINEAR, first, 0, second)

    def make_operation_cos_sin(self, op_num, angle):
        angle_rad = self.convert_to_radian(angle)
        return self.make_operation(op_num, self.ROTATION, self.CIRCULAR, self.K_CIRCULAR, 0, angle_rad)

    def make_operation_cosh_sinh(self, op_num, number):
        return self.make_operation(op_num, self.ROTATION, self.HYPERBOLIC, 0, 0, number)

    def make_operation_division(self, op_num, num, denum):
        return self.make_operation(op_num, self.VECTORING, self.LINEAR, denum, num, 0)

    def make_operation_arctangent(self, op_num, num, denum):
        return self.make_operation(op_num, self.VECTORING, self.CIRCULAR, denum, num, 0)

    def make_operation_arctanh_and_sqrt(self, op_num, num, denum):
        return self.make_operation(op_num, self.VECTORING, self.HYPERBOLIC, denum, num, 0)

    def run_batch(self, operations):
        # Write the four operations contained in operations to the SPI
        for operation in operations:
            for packet in operation:
                self.config.write_spi(packet, 0.1)

        self.config.reset_FPGA()
        sleep(0.5)

        type_result = ["x", "y", "z", "cycle_counter"]
        result_batch = {name : [0]*len(operations) for name in type_result}
        # Get the results
        for op in range(len(operations)):
            for i, name_result in enumerate(type_result):
                raw = self.config.read_spi(4 * op + i)

                if name_result == "cycle_counter":
                    result_batch[name_result][op] = (
                        (raw[1] << 24) |
                        (raw[2] << 16) |
                        (raw[3] << 8) |
                        raw[4]
                    )
                else:
                    result_batch[name_result][op] = self.fixed_point_to_float(raw)

        return result_batch


def run_all_in_batches(run_pgm: Run, op_builders, batch_size=4):
    """
    Run a list of op_builder, which are callables that only depends on the op_num.
    Run them in batches with batch_size (4 according to the assembly program).
    The last batch, when it does not reach size 4, is filled with (0 * 0)
    """
    all_results = {"x": [], "y": [], "z": [], "cycle_counter": []}

    for start in range(0, len(op_builders), batch_size):
        chunk = op_builders[start:start + batch_size]
        batch_ops = [builder(op_num) for op_num, builder in enumerate(chunk)]

        for pad_idx in range(len(chunk), batch_size):
            batch_ops.append(run_pgm.make_operation_product(pad_idx, 0, 0))

        batch_res = run_pgm.run_batch(batch_ops)

        for key in all_results:
            all_results[key].extend(batch_res[key][:len(chunk)])

    return all_results


def main():
    # ---- Setup ----
    config = Configuration(ARM_RESET_PIN)
    config.setup()
    run_pgm = Run(config)

    # ---- 1. Cosine and sine ----
    angles = [30, 150, -150, 0]
    expected_cos = [0.866025, -0.866025, -0.866025, 1]
    expected_sin = [0.5, 0.5, -0.5, 0]

    cos_builders = [
        (lambda op_num, a=angle: run_pgm.make_operation_cos_sin(op_num, a))
        for angle in angles
    ]
    result_cos_sin = run_all_in_batches(run_pgm, cos_builders)

    for i, angle in enumerate(angles):
        cos = result_cos_sin["x"][i]
        sin = result_cos_sin["y"][i]
        z = result_cos_sin["z"][i]
        print(f"----- Cosine and sine of {angle}° -----")
        print(f"Result cycle : {result_cos_sin['cycle_counter'][i]}")
        if abs(cos - expected_cos[i]) >= run_pgm.TOL:
            print("!!!!!!!!!!!!!!!!! DIFFERENT RESULTS !!!!!!!!!!!!!!!!!")
        print(f"cos({angle}°) = {cos:.6f} (expected : {expected_cos[i]})")
        if abs(sin - expected_sin[i]) >= run_pgm.TOL:
            print("!!!!!!!!!!!!!!!!! DIFFERENT RESULTS !!!!!!!!!!!!!!!!!")
        print(f"sin({angle}°) = {sin:.6f} (expected : {expected_sin[i]})")
        print(f"Final z value : {z}")

    # ---- 2. Arctangent ----
    args = [1, 2, -1, -50]
    expected_arctan = [45, 63.434948, -45, -88.854237]

    arctan_builders = [
        (lambda op_num, a=arg: run_pgm.make_operation_arctangent(op_num, a, 1))
        for arg in args
    ]
    result_arctan = run_all_in_batches(run_pgm, arctan_builders)

    for i, arg in enumerate(args):
        arctan_deg = run_pgm.convert_from_radian(result_arctan["z"][i])
        y = result_arctan["y"][i]
        print(f"----- Arctangent of {arg}/1 -----")
        print(f"Result cycle : {result_arctan['cycle_counter'][i]}")
        if abs(arctan_deg - expected_arctan[i]) >= run_pgm.TOL:
            print("!!!!!!!!!!!!!!!!! DIFFERENT RESULTS !!!!!!!!!!!!!!!!!")
        print(f"arctan({arg}) = {arctan_deg:.6f} (expected : {expected_arctan[i]})")
        print(f"Final y value : {y}")

    # ---- 3. Product ----
    factors_1 = [0.5, 0, -1, -0.6, 12]
    factors_2 = [0.5, 1, 0.5, -0.7, 0.5]
    expected_product = [0.25, 0, -0.5, 0.42, 6]

    product_builders = [
        (lambda op_num, f1=first, f2=second: run_pgm.make_operation_product(op_num, f1, f2))
        for first, second in zip(factors_1, factors_2)
    ]
    result_product = run_all_in_batches(run_pgm, product_builders)

    for i, (first, second) in enumerate(zip(factors_1, factors_2)):
        product = result_product["y"][i]
        z = result_product["z"][i]
        print(f"----- Product of {first} by {second} -----")
        print(f"Result cycle : {result_product['cycle_counter'][i]}")
        if abs(product - expected_product[i]) >= run_pgm.TOL:
            print("!!!!!!!!!!!!!!!!! DIFFERENT RESULTS !!!!!!!!!!!!!!!!!")
        print(f"{first} * {second} = {product:.6f} (expected : {expected_product[i]})")
        print(f"Final z value : {z}")

    # ---- 4. Division ----
    nums = [0.5, -0.5, 0.3, 1, 12, 12]
    denums = [1.5, -0.25, -1, 0, 2, 12]
    expected_quotient = [0.333333, 2, -0.3, 10000, 10000, 1.0]

    division_builders = [
        (lambda op_num, n=num, d=denum: run_pgm.make_operation_division(op_num, n, d))
        for num, denum in zip(nums, denums)
    ]
    result_division = run_all_in_batches(run_pgm, division_builders)

    for i, (num, denum) in enumerate(zip(nums, denums)):
        quotient = result_division["z"][i]
        y = result_division["y"][i]
        print(f"----- Division of {num} by {denum} -----")
        print(f"Result cycle : {result_division['cycle_counter'][i]}")
        if abs(quotient - expected_quotient[i]) >= run_pgm.TOL:
            print("!!!!!!!!!!!!!!!!! DIFFERENT RESULTS !!!!!!!!!!!!!!!!!")
        print(f"{num} / {denum} = {quotient:.6f} (expected : {expected_quotient[i]})")
        print(f"Final y value : {y}")

    # ---- 5. Cosh and sinh ----
    args = [0, 0.5, -0.5]
    expected_cosh = [1, 1.127626, 1.127626]
    expected_sinh = [0, 0.521095, -0.521095]

    cosh_builders = [
        (lambda op_num, a=arg: run_pgm.make_operation_cosh_sinh(op_num, a))
        for arg in args
    ]
    result_cosh_sinh = run_all_in_batches(run_pgm, cosh_builders)

    for i, arg in enumerate(args):
        cosh = result_cosh_sinh["x"][i]
        sinh = result_cosh_sinh["y"][i]
        z = result_cosh_sinh["z"][i]
        print(f"----- Cosh and sinh of {arg} -----")
        print(f"Result cycle : {result_cosh_sinh['cycle_counter'][i]}")
        if abs(cosh - expected_cosh[i]) >= run_pgm.TOL_HYPERBOLIC:
            print("!!!!!!!!!!!!!!!!! DIFFERENT RESULTS !!!!!!!!!!!!!!!!!")
        print(f"cosh({arg}) = {cosh:.6f} (expected : {expected_cosh[i]})")
        if abs(sinh - expected_sinh[i]) >= run_pgm.TOL_HYPERBOLIC:
            print("!!!!!!!!!!!!!!!!! DIFFERENT RESULTS !!!!!!!!!!!!!!!!!")
        print(f"sinh({arg}) = {sinh:.6f} (expected : {expected_sinh[i]})")
        print(f"Final z value : {z}")

    # ---- 6. Arctanh and sqrt_diff ----
    nums = [-0.21, 0.0, -0.6, 0.7, 0, 2]
    denums = [0.5, 0.5, 1, 1, 3, 1]
    expected_arctanh = [-0.447692, 0.0, -0.693147, 0.867301, 0, 100000]
    expected_sqrt = [0.376523, 0.414890, 0.663825, 0.592583, 2.489345, 100000]

    arctanh_builders = [
        (lambda op_num, n=num, d=denum: run_pgm.make_operation_arctanh_and_sqrt(op_num, n, d))
        for num, denum in zip(nums, denums)
    ]
    result_arctanh = run_all_in_batches(run_pgm, arctanh_builders)

    for i, (num, denum) in enumerate(zip(nums, denums)):
        arctanh = result_arctanh["z"][i]
        sqrt = result_arctanh["x"][i]
        y = result_arctanh["y"][i]
        print(f"----- Arctanh of {num} over {denum} -----")
        print(f"Result cycle : {result_arctanh['cycle_counter'][i]}")
        if abs(arctanh - expected_arctanh[i]) >= run_pgm.TOL_HYPERBOLIC:
            print("!!!!!!!!!!!!!!!!! DIFFERENT RESULTS !!!!!!!!!!!!!!!!!")
        print(f"arctanh({num} / {denum}) = {arctanh:.6f} (expected : {expected_arctanh[i]})")
        if abs(sqrt - expected_sqrt[i]) >= run_pgm.TOL_HYPERBOLIC:
            print("!!!!!!!!!!!!!!!!! DIFFERENT RESULTS !!!!!!!!!!!!!!!!!")
        print(f"sqrt({denum}² - {num}²) / K_HYPERBOLIC = {sqrt:.6f} (expected : {expected_sqrt[i]})")
        print(f"Final y value : {y}")

    # ---- Final reset ----
    config.reset_FPGA(0.1, 0.0)


if __name__ == "__main__":
    main()