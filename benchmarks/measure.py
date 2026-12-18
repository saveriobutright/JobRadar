"""Python 3.10+; run against a local, isolated benchmark database only."""
import csv
import http.client
import json
import statistics
import sys
import time

def run(port, endpoint, expected, output):
    connection = http.client.HTTPConnection("127.0.0.1", port, timeout=30)
    samples = []
    for i in range(320):
        start = time.perf_counter_ns()
        connection.request("GET", endpoint)
        response = connection.getresponse()
        payload = response.read()
        elapsed = (time.perf_counter_ns() - start) / 1e6
        data = json.loads(payload)
        if response.status != 200 or not (data["totalItems"] == expected and len(data["items"]) == 20):
            raise RuntimeError(f"Unexpected result at request {i} for {endpoint}")
        if i >= 20:
            samples.append(elapsed)
    connection.close()
    print(endpoint, f"mean={statistics.mean(samples):.2f} ms",
          f"median={statistics.median(samples):.2f} ms",
          f"p95={sorted(samples)[284]:.2f} ms")
    csv.writer(output).writerows((endpoint, ms) for ms in samples)


if __name__ == "__main__":
    with open(sys.argv[1], "x", newline="") as output:
        run(18480, "/api/jobs?page=1&size=20", 100000, output)
        run(18480, "/api/jobs?page=1&size=20&query=Java", 25000, output)
