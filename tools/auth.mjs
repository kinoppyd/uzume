// Launched by the local presenter. Never pass the admin key on argv.
try {
  const response = await fetch(process.argv[2], {
    headers: {Authorization: `Bearer ${process.env.UZUME_ADMIN_KEY}`},
    redirect: 'error',
    signal: AbortSignal.timeout(15000)
  });
  process.stdout.write(JSON.stringify([response.status, await response.json()]));
} catch {
  process.exitCode = 1;
}
