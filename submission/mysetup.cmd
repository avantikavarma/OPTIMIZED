# mysetup.cmd (course version 1.0, stepsize set to the measured minimum)
#--- Simulation stepsize. Modify to find the minimum cycle time of your design.
stepsize 3.94

# set input vectors
vector ina  in7 in6 in5 in4 in3 in2 in1 in0
vector clr clear

#--- set output vectors
vector acc      acc7 acc6 acc5 acc4 acc3 acc2 acc1 acc0
vector max      max7 max6 max5 max4 max3 max2 max1 max0
vector zer0     zero

#--- Open an analyzer window showing key signals
analyzer clk
analyzer ina clr
analyzer zer0
analyzer acc
analyzer max
