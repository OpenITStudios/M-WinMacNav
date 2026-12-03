#ifndef WINMACNAV_CPU_TEMPERATURE_H
#define WINMACNAV_CPU_TEMPERATURE_H

// Returns the hottest recognized CPU sensor in Celsius, or NAN if unavailable.
// Call only from the serial monitoring worker.
double winmacnav_cpu_temperature(void);

#endif
