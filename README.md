# capstone-pea-project
This polynomial evaluation accelerator project was for a senior digital systems capstone.
I contributed to design 2 for the hardware implementations. The goal of this project was to explore 
how different design choices affect performance. The second design uses Horners method for polynomial evaluation
which we expeted to be more area efficent than design 1 at the cost of evaluation speed.

I have decided to continue working with this project to familiarize myself with open source tools (oss cad) and continue experimenting with different designs. 
Design 3 is a new design disregarding the LIDE framework required by the capstone cirriculum.

The baseline PEA has 4 commands: 
STP - load  N coefficents x-,...,xn into coefficent vector A
EVP - evaluate the polynomial with coefficents from coefficent vector A with input x
EVB - evaluate the polynomial with coefficents from vector A, b times with values b0,...,xb
RST - reset the PEA to an initial state

PEA+ is an extended PEA with two additional instructions
CCV - edit an entry I in coeffivent vector A
SMU - evaluate the polynomial with coefficents from coefficent vector A with input x multiplied by scalar s

USAGE:                     EXAMPLE:
STP A, N. x0,...,xn+1      STP 0, 3, 1, 2, 3, 4  
EVP A, x                   EVP 0, 1  
EVB A, b, x0,...,xb        EVB 1, 2, 4, 5  
RST                        RST  
CCV A, I, x                CCV 0, 1, 9  
SMU A, s, x                SMU 4, 7, 8

# Note:  
0 <= A <= 7  
0 <= N <= 10  
0 <= b <= 31  
0 <= I <= 10  
x, s are 16-bit signed integers  
cv, with left index = 0, [1, 2, 3, 4, 0, 6] is equivalent to the polynomial 1 + 2x + 3x^2 + 4x^3 +6x^5