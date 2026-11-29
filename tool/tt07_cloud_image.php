<?php
// Deterministic, identifier-free image for the authorized fictional TT07 case.
if (PHP_SAPI !== 'cli') { http_response_code(404); exit(1); }
$image = imagecreatetruecolor(1300, 700);
$white = imagecolorallocate($image, 255, 255, 255);
$blue = imagecolorallocate($image, 0, 77, 125);
$black = imagecolorallocate($image, 25, 25, 25);
imagefill($image, 0, 0, $white);
$font = 'C:/Windows/Fonts/arial.ttf';
if (!is_file($font)) { throw new RuntimeException('Local fixture font unavailable.'); }
imagettftext($image, 35, 0, 45, 75, $blue, $font, 'DATOS FICTICIOS TT-07');
imagettftext($image, 23, 0, 45, 130, $black, $font, 'SIN USO CLINICO. SOLO PRUEBA DE SOFTWARE.');
imagettftext($image, 25, 0, 45, 240, $blue, $font, 'PARAMETRO');
imagettftext($image, 25, 0, 660, 240, $blue, $font, 'RESULTADO');
imagettftext($image, 25, 0, 1000, 240, $blue, $font, 'UNIDAD');
imageline($image, 45, 265, 1240, 265, $blue);
imagettftext($image, 33, 0, 45, 350, $black, $font, 'Parametro demo');
imagettftext($image, 33, 0, 730, 350, $black, $font, '80');
imagettftext($image, 33, 0, 1000, 350, $black, $font, 'u/demo');
imagettftext($image, 21, 0, 45, 540, $black, $font, 'No contiene nombres, folios ni identificadores de pacientes.');
imagettftext($image, 21, 0, 45, 600, $black, $font, 'Revisar la propuesta antes de guardar el borrador ficticio.');
$path = dirname(__DIR__).'/build/tt07-20261128/TT07-CLOUD-FICTICIA.png';
imagepng($image, $path);
echo json_encode(['fictional_image_prepared' => true, 'sha256' => hash_file('sha256', $path)]).PHP_EOL;
