# FPGA CORDIC Implementation in SystemVerilog.

### Conventions

| **Variable**    | **Value** | **Meaning** |
| :-------- | :-------: | :------- |
| Mode  | 0 | Rotation |
| Mode | 1 | Vectoring |
| Coordinates system | 00 | Linear mode |
| Coordinates system | 01 | Circular mode |
| Coordinates system | 11 | Hyperbolic mode |
| Coordinates system | 10 | Defaults on linear mode |

* Angles in radians (expect in the raspberry script where they can be expressed in degrees, as specified by the docstrings)
	* Circular rotation mode : angle must be between -pi and pi
* Numbers in fixed-point format, with Q7.24 format (1 sign bit, 7 whole part bit and 24 decimal part bits), 2's complement
OLD FORMAT:
* Numbers in fixed-point format, with Q1.30 format (1 sign bit, 1 whole part bit and 30 decimal part bits), 2's complement
    * Ne jamais dépasser 1.9999... dans aucun cas (donc x + ... / y + ... / z + ...)
    => Essayer de rester < 0.66 pour les éléments des fractions

* Inputs (values, mode and coordinate system) must be stable for 2 cycles

### Input restrictions

|                 | Rotation mode (0)   | Vectoring mode (1) |
|-----------------|---------------------|--------------------|
| Linear (00)     | \|z_in\| < 1.999984 | \|y_0/x_0\| < 2    |
| Circular (01)   | -pi <= z_in <= pi   |                    |
| Hyperbolic (11) | \|z_in\| < 1.118158 |                    |

### Memory mapping
/* MAPPING CORDIC
	‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾
	 0x0600 : Configuration & Control : bit 25:24 = coord_system ; bit 16 = mode ; bit 0 = done (when writing) or start (when reading)
	 0x0604 : x_init
	 0x0608 : y_init
	 0x060C : z_init
	 0x0610 : x_out
	 0x0614 : y_out
	 0x0618 : z_out
	________________________________________________________ */

### Potentielles améliorations
* !!! WHAT HAPPENS IF DIVIDE BY 0 ?? IF NEGATIVE NUMBER -> preprocessing
* Transformer le number format vers Q7.24
* 3 LUTs pour z (une pour 2^-i en linéaire) VS calculer le deuxième input de z en mode linéaire on-the-fly
* Fusionner le résultat de la LUT pour linéaire, ciruclar et hyperbolic après i=10
* Restreindre l'angle entre -45° et 45° (et assurer l'angle entre -99.7° et 99.7°)
* On considère pour le moment que l'input x est déjà K en cas rotation circulaire ; ajouter un mécanisme de sélection des inputs corrects selon l'opération à effectuer
* Peut-être étendre le nombre de bit de la partie entière pour éviter les overflows durant les itérations

# Organisation
## Absolument
- Preprocessing Unit (Maëlle)
	- Réduction de quadrant
	- Negate the values en vectoring (QUESTION : Est-ce qu'il faut ajuster le quadrant pour la tangente ? Pour les autres ?)
	- Initialize "implicit" values (genre y à 0, x à K, ce genre de trucs)
- DONE : Change number format to Q7.24 (Maëlle)
	- Est-ce que Q7.24 n'est pas un peu excessif, avec les bornes de convergence déjà restrictive ?
- Performance measurements (A deux, ce jeudi)
- DONE : Ecrire les cas dans le script Raspberry (Maëlle)
- DONE : Reduce iteration number from 32 to 16
- Trouver / demander comment faire à la présentation puisque pas le wifi
## If time allows
- Pipelined architecture
