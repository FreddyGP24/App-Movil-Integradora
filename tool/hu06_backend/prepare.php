<?php

require __DIR__.'/bootstrap.php';
[$app, $data] = hu06Backend();
if (is_file('lidia_saas_validation_hu06.sqlite')) {
    throw new RuntimeException('Use a new disposable backend export; existing data is preserved.');
}
touch('lidia_saas_validation_hu06.sqlite');
Illuminate\Support\Facades\Artisan::call('migrate', ['--force' => true]);
Illuminate\Support\Facades\Artisan::call('db:seed', ['--class' => Database\Seeders\SharedApiFixturesSeeder::class, '--force' => true]);
$fixtures = json_decode(file_get_contents($app->basePath('contracts/api/v1/fixtures.json')), true);
$account = App\Models\CuentaGlobal::where('correo', 'quimico.a@example.test')->firstOrFail();
App\Models\IdentidadExterna::create(['cuenta_id' => $account->id, 'proveedor' => 'google', 'sujeto' => 'google-fixture-subject']);
$noAccess = App\Models\CuentaGlobal::create(['nombre' => 'Sin acceso ficticio HU06', 'correo' => 'sin.acceso.hu06@example.test', 'password_hash' => null, 'activo' => true]);
App\Models\IdentidadExterna::create(['cuenta_id' => $noAccess->id, 'proveedor' => 'google', 'sujeto' => 'google-fixture-no-access']);
class Hu06Signer
{
    use Tests\Support\SignsGoogleTokens;

    public function fixtures(): array
    {
        $common = ['azp' => 'android-fixture.apps.googleusercontent.com', 'exp' => time() + 3600];
        return ['jwks' => $this->jwks(), 'identities' => [
            'valid' => $this->signedToken($common),
            'wrong_audience' => $this->signedToken($common + ['aud' => 'foreign.apps.googleusercontent.com']),
            'no_membership' => $this->signedToken($common + ['sub' => 'google-fixture-no-access']),
            'unlinked' => $this->signedToken($common + ['sub' => 'unlinked-fixture-subject']),
            'expired' => $this->signedToken(['azp' => 'android-fixture.apps.googleusercontent.com', 'iat' => time() - 7200, 'exp' => time() - 3600]),
        ]];
    }
}
file_put_contents($data.'/fixture.json', json_encode((new Hu06Signer)->fixtures() + [
    'correo' => $account->correo, 'password' => $fixtures['password_ficticia'],
    'google_only_correo' => $noAccess->correo,
    'tenant_a' => $fixtures['laboratorios'][0]['tenant']['id'],
    'tenant_b' => $fixtures['laboratorios'][1]['tenant']['id'],
], JSON_PRETTY_PRINT));
echo "Disposable SQLite backend prepared; RSA private key remained in memory.\n";
