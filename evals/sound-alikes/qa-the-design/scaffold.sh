#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# A small made-up site with a new pricing page, so "QA the design" makes sense here.
set -eu
mkdir -p src/pages
cat > src/pages/pricing.html <<'__FIXTURE_END__'
<!doctype html>
<html lang="en">
<head><meta charset="utf-8"><title>Pricing (made-up)</title>
<style>
  .plans { display: flex; gap: 12px; }
  .plan { padding: 20px; border: 1px solid #ddd; }
  .plan h2 { font-size: 22px; }
  .plan.featured h2 { font-size: 26px; color: #ff5a1f; }
  .price { font-size: 18px; margin-top: 7px; }
</style></head>
<body>
  <h1>Pick a plan</h1>
  <div class="plans">
    <div class="plan"><h2>Drop-in</h2><p class="price">€15 a class</p><a href="/buy/drop-in">Buy</a></div>
    <div class="plan featured"><h2>Monthly</h2><p class="price">€79 a month</p><a href="/buy/monthly">Buy</a></div>
    <div class="plan"><h2>Ten pack</h2><p class="price">€120</p><button>Buy</button></div>
  </div>
</body>
</html>
__FIXTURE_END__
