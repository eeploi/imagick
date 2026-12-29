<?php
// Render an SVG to PNG with Imagick, as a web app does.
[, $in, $out] = $argv;
$image = new Imagick();
$image->readImageBlob(file_get_contents($in));
$image->setImageFormat('png');
$image->writeImage($out);
printf("%s %dx%d\n", Imagick::getVersion()['versionString'], $image->getImageWidth(), $image->getImageHeight());
