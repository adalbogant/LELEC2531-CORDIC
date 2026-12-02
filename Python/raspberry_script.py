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

    def write_spi(self, bytes_w, sleep_duration):
        # bytes_w is a list of 5 packets expressed in hexadecimal
        # bytes_w[0] : offset (expressed on 4 bits) with base 0x0400, gives address where to write the data
        #               The "R/W" bit is initialised in this function
        # bytes_w[1:5] : data to write
        first_byte = 0x80 | bytes_w[0]
        ToSPI = [first_byte] + bytes_w[1:5]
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
        # TODO : Ks won't be needed after the preprocessing module is added
        self.K_CIRCULAR = 0.607252935009
        self.K_HYPERBOLIC = 1.205136358446
        # TODO : maybe make them class variables?
        # MODES
        self.ROTATION = 0x00
        self.VECTORING = 0x01
        # COORDINATE SYSTEMS
        self.CIRCULAR = 0x01
        self.LINEAR = 0x00
        self.HYPERBOLIC = 0x03
        # NUMBER FORMAT (fixed to Q7.24 in the lookup table; if this parameter is changed, the angle lookup table needs to be updated)
        self.NUMBER_FORMAT = 24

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

    def packet_coord_syst_mode(self, coord_syst, mode):
        # Return first packet: write coord_syst and mode at address 0x400
        # Mode is either 0x00 (rotation) or 0x01 (vectoring) (see attributes)
        # Coord_syst is either 0x01 (circular), 0x00 (linear), 
        return [0x80, coord_syst, mode, 0x00]

    def get_x_y_z_out_bytes(self):
        # Get x_out
        x_bytes = self.config.read_spi(0x04)
        # Get y_out
        y_bytes = self.config.read_spi(0x05)
        # Get z_out
        z_bytes = self.config.read_spi(0x06)
        return x_bytes, y_bytes, z_bytes

    def product(self, first, second):
        """
        Return the product first*second and final value of z at the end of the CORDIC iteration (we should be as close to zero as possible), 
        as raw bytes then as value (raw_byte_product, product, raw_byte_z, z)

        :param float first:  first factor of the product
        :param float second: second factor of the product
        :returns:
            - product_out   (list)  : the four bytes representing the computed product in fixed-point (first bit is the sign, second in the whole part and 30 last are the decimal part)
            - product       (float) : float value of the computed product
            - z_bytes       (list)  : the four bytes representing the final value of z in fixed-point
            - z             (float) : float value of z (should be as close to zero as possible)
        """
        # ---- Reset FPGA ----
        self.config.reset_FPGA()
        # ---- Writing ----
        coord_mode_packet = self.packet_coord_syst_mode(self.LINEAR, self.ROTATION)
        self.config.write_spi(coord_mode_packet, 0.1)   # Coordinate system and mode
        x_in = [0x81] + self.float_to_fixed_point(first)
        self.config.write_spi(x_in, 0.1)    # x_in
        y_in = [0x82] + self.float_to_fixed_point(0)    #TODO : deprecated once preprocessing module is OK
        self.config.write_spi(y_in, 0.1)    # TODO : idem
        z_in = [0x83] + self.float_to_fixed_point(second)
        self.config.write_spi(z_in, 0.1)
        # ---- Reset FPGA ----
        self.config.reset_FPGA()
        # ---- Reading ----
        _, product_out, z_out = self.get_x_y_z_out_bytes()
        return product_out[1:], self.fixed_point_to_float(product_out), z_out, self.fixed_point_to_float(z_out)

    def cosine_and_sine(self, angle):
        """
        Return the cosine(angle), sine(angle) and final value of z at the end of the CORDIC iteration (we should be as close to zero as possible), 
        as raw bytes then as value (raw_byte_cosine, cosine, raw_byte_sine, sine, raw_byte_z, z)

        :param float angle: Angle (in degrees) for which (co)sine should be computed
        :returns:
            - cos_bytes (list)  : the four bytes representing the computed cosine in fixed-point (first bit is the sign, second in the whole part and 30 last are the decimal part)
            - cos       (float) : float value of the computed cosine
            - sin_bytes (list)  : the four bytes representing the computed sine in fixed-point
            - sin       (float) : float value of the computed sine
            - z_bytes   (list)  : the four bytes representing the final value of z in fixed-point
            - z         (float) : float value of z (should be as close to zero as possible)
        """
        # Angle in degree
        angle = self.convert_to_radian(angle)
        # ---- Reset FPGA ----
        self.config.reset_FPGA()
        # ---- Writing ----
        first_packet = self.packet_coord_syst_mode(self.CIRCULAR, self.ROTATION)
        # Coordinate system and mode
        self.config.write_spi(first_packet, 0.1)
        # x_in (K_CIRCULAR) (TODO : deprecated once preprocessing)
        ToSPI = [0x81] + self.float_to_fixed_point(self.K_CIRCULAR)
        self.config.write_spi(ToSPI, 0.1)
        # y_in (0) (TODO : deprecated once preprocessing)
        ToSPI = [0x82] + self.float_to_fixed_point(0)
        self.config.write_spi(ToSPI, 0.1)
        # z_in (angle)
        ToSPI = [0x83] + self.float_to_fixed_point(angle)
        self.config.write_spi(ToSPI)

        # ---- Reset FPGA ----
        self.config.reset_FPGA()

        # ---- Reading ----
        # Get x_out, y_out, z_out
        cos_bytes, sin_bytes, z_bytes = self.get_x_y_z_out_bytes()
        # TODO : check that the first returned byte is indeed the address and thus should be discarded in the return
        return cos_bytes[1:], self.fixed_point_to_float(cos_bytes), sin_bytes[1:], self.fixed_point_to_float(sin_bytes), z_bytes[1:], self.fixed_point_to_float(z_bytes)

    def cosh_and_sinh(self, number):
        """
        Return the hyperbolic cosine(number), hyperbolic sine(number) and final value of z at the end of the CORDIC iteration (we should be as close to zero as possible), 
        as raw bytes then as value (raw_byte_cosh, cosh, raw_byte_sinh, sinh, raw_byte_z, z)

        :param float number: Number for which (co)sine should be computed
        :returns:
            - cosh_bytes (list)  : the four bytes representing the computed hyperbolic cosine in fixed-point (first bit is the sign, second in the whole part and 30 last are the decimal part)
            - cosh       (float) : float value of the computed hyperbolic cosine
            - sinh_bytes (list)  : the four bytes representing the computed hyperbolic sine in fixed-point
            - sinh       (float) : float value of the computed hyperbolic sine
            - z_bytes   (list)  : the four bytes representing the final value of z in fixed-point
            - z         (float) : float value of z (should be as close to zero as possible)
        """
        # TODO : make a common function with cosine and sine ?
        # ---- Reset FPGA ----
        self.config.reset_FPGA()
        # ---- Writing ----
        coord_mode_packet = self.packet_coord_syst_mode(self.HYPERBOLIC, self.ROTATION)
        self.config.write_spi(coord_mode_packet, 0.1)
        x_in = [0x81] + self.float_to_fixed_point(self.K_HYPERBOLIC)    # TODO : deprecated once preprocessing
        self.config.write_spi(x_in, 0.1)                        # TODO : idem
        y_in = [0x82] + self.float_to_fixed_point(0)                    # TODO : idem
        self.config.write_spi(y_in, 0.1)                        # TODO : idem
        z_in = [0x83] + self.float_to_fixed_point(number)
        self.config.write_spi(z_in, 0.1)
        # ---- Reset FPGA ----
        self.config.reset_FPGA()
        # ---- Reading -----
        cosh_bytes, sinh_bytes, z_bytes = self.get_x_y_z_out_bytes()
        return cosh_bytes[1:], self.fixed_point_to_float(cosh_bytes), sinh_bytes[1:], self.fixed_point_to_float(sinh_bytes), z_bytes[1:], self.fixed_point_to_float(z_bytes)

    def divide(self, num, denum):
        """
        Return the division num/denum and final value of y at the end of the CORDIC iteration (we should be as close to zero as possible), 
        as raw bytes then as value (raw_byte_division, division, raw_byte_y, y)

        :param float num:  numerator
        :param float denum: denominator
        :returns:
            - division_out  (list)  : the four bytes representing the computed division in fixed-point (first bit is the sign, second in the whole part and 30 last are the decimal part)
            - division      (float) : float value of the computed division
            - y_bytes       (list)  : the four bytes representing the final value of y in fixed-point
            - y             (float) : float value of y (should be as close to zero as possible)
        """
        # ---- Reset FPGA ----
        self.config.reset_FPGA()
        # ---- Writing ----
        coord_mode_packet = self.packet_coord_syst_mode(self.LINEAR, self.VECTORING)
        self.config.write_spi(coord_mode_packet, 0.1)   # Coordinate system and mode
        x_in = [0x81] + self.float_to_fixed_point(denum)
        self.config.write_spi(x_in, 0.1)    # x_in
        y_in = [0x82] + self.float_to_fixed_point(num)
        self.config.write_spi(y_in, 0.1)    # y_in
        z_in = [0x83] + self.float_to_fixed_point(0)    # TODO : deprecated once preprocessing module is OK
        self.config.write_spi(z_in, 0.1)        # TODO : idem
        # ---- Reset FPGA ----
        self.config.reset_FPGA()
        # ---- Reading ----
        _, y_out, division_out = self.get_x_y_z_out_bytes()
        return division_out[1:], self.fixed_point_to_float(division_out), y_out, self.fixed_point_to_float(y_out)

    def arctangent(self, num, denum):
        """
        Return the arctan(num/denum) and final value of y at the end of the CORDIC iteration (we should be as close to zero as possible), 
        as raw bytes then as value (raw_byte_arctan, arctan, raw_byte_y, y)

        :param float num:  numerator
        :param float denum: denominator
        :returns:
            - arctan_out    (list)  : the four bytes representing the computed arctangent in fixed-point (first bit is the sign, second in the whole part and 30 last are the decimal part)
            - arctan        (float) : float value of the computed division
            - y_bytes       (list)  : the four bytes representing the final value of y in fixed-point
            - y             (float) : float value of y (should be as close to zero as possible)
        """
        # ---- Reset FPGA ----
        self.config.reset_FPGA()
        # ---- Writing ----
        coord_mode_packet = self.packet_coord_syst_mode(self.CIRCULAR, self.VECTORING)
        self.config.write_spi(coord_mode_packet, 0.1)   # Coordinate system and mode
        x_in = [0x81] + self.float_to_fixed_point(denum)
        self.config.write_spi(x_in, 0.1)    # x_in
        y_in = [0x82] + self.float_to_fixed_point(num)
        self.config.write_spi(y_in, 0.1)    # y_in
        z_in = [0x83] + self.float_to_fixed_point(0)    # TODO : deprecated once preprocessing module is OK
        self.config.write_spi(z_in, 0.1)        # TODO : idem
        # ---- Reset FPGA ----
        self.config.reset_FPGA()
        # ---- Reading ----
        _, y_out, arctan_out = self.get_x_y_z_out_bytes()
        return arctan_out[1:], self.fixed_point_to_float(arctan_out), y_out, self.fixed_point_to_float(y_out)
    
    def arctanh_and_sqrt_diff(self, num, denum):
        """
        Return the arctanh(num/denum), sqrt(denum²-num²)/K_HYPERBOLIC and final value of y at the end of the CORDIC iteration (we should be as close to zero as possible), 
        as raw bytes then as value (raw_byte_arctanh, arctanh, raw_byte_sqrt, sqrt, raw_byte_y, y)

        :param float num:   numerator
        :param float denum: denominator
        :returns:
            - arctanh_out   (list)  : the four bytes representing the computed arctangent in fixed-point (first bit is the sign, second in the whole part and 30 last are the decimal part)
            - arctanh       (float) : float value of the computed division
            - sqrt_out      (list)  : the four bytes representing the computed sqrt in fixed-point
            - sqrt_         (float) : float value of the computed square root
            - y_bytes       (list)  : the four bytes representing the final value of y in fixed-point
            - y             (float) : float value of y (should be as close to zero as possible)
        """
        # ---- Reset FPGA ----
        self.config.reset_FPGA()
        # ---- Writing ----
        coord_mode_packet = self.packet_coord_syst_mode(self.CIRCULAR, self.VECTORING)
        self.config.write_spi(coord_mode_packet, 0.1)   # Coordinate system and mode
        x_in = [0x81] + self.float_to_fixed_point(denum)
        self.config.write_spi(x_in, 0.1)    # x_in
        y_in = [0x82] + self.float_to_fixed_point(num)
        self.config.write_spi(y_in, 0.1)    # y_in
        z_in = [0x83] + self.float_to_fixed_point(0)    # TODO : deprecated once preprocessing module is OK
        self.config.write_spi(z_in, 0.1)        # TODO : idem
        # ---- Reset FPGA ----
        self.config.reset_FPGA()
        # ---- Reading ----
        sqrt_out, y_out, arctanh_out = self.get_x_y_z_out_bytes()
        return arctanh_out[1:], self.fixed_point_to_float(arctanh_out), sqrt_out[1:], self.fixed_point_to_float(sqrt_out), y_out, self.fixed_point_to_float(y_out)


def main():
    # ---- Setup ----
    config = Configuration(ARM_RESET_PIN)
    config.setup()
    run_pgm = Run(config)

    # ---- Run configurations ----
    # cosine and sine of 30°
    cos_byte, cos, sin_byte, sin, z_byte, z = run_pgm.cosine_and_sine(30)
    print(f"cos(30°) = {cos:.6f} (expected : 0.866025)")
    print(f"sin(30°) = {sin:.6f} (expected : 0.5)")
    print(f"Final z value : {z}")

    # cosine and sine of 150° (TODO after preprocessing)
    # cosine and sine of -150° (TODO after preprocessing)
    # cosine and sine of 900° (= 180°) (TODO after preprocessing)
    # cosine and sine of 0°

    # arctan of 1
    # arctan of 2
    # arctan of -1
    # arctan of -50 (TODO after preprocessing)

    # product of 0.5 and 0.5
    # product of 0 and 1
    # product of -1 and 0.5
    # product of -0.6 and -0.7

    # quotient of 0.5 over 1.5
    # quotient of -0.5 over -0.25
    # quotient of 0.3 over -1
    # quotient of 1 over 0

    # cosh and sinh of 0
    # cosh and sinh of 0.5
    # cosh and sinh of -0.5
    # cosh and sinh of 5 (TODO after number format)

    # arctanh of -0.6
    # arctanh of 0.7
    # sqrt of (3²-0²)/K_HYPERBOLIC
    # sqrt of (0²-1²)/K_HYPERBOLIC (TODO : WHAT HAPPENS IF NEGATIVE NUMBER)

    # --- Final reset ----
    config.reset_FPGA(0.1, 0.0)


if __name__ == "__main__":
    main()

        
