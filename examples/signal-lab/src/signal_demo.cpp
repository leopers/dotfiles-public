#include <cmath>
#include <iostream>
#include <vector>

// Compute the RMS amplitude of a discrete-time signal.
double rms(const std::vector<double>& signal) {
    double sum = 0.0;
    for (double value : signal) {
        sum += value * value;
    }
    return std::sqrt(sum / signal.size());
}

int main() {
    constexpr double pi = 3.141592653589793;
    std::vector<double> signal;
    for (int n = 0; n < 1000; ++n) {
        signal.push_back(std::sin(2 * pi * 8 * n / 1000));
    }
    std::cout << "Samples: " << signal.size() << '\n';
    std::cout << "RMS amplitude: " << rms(signal) << '\n';
    return 0;
}
