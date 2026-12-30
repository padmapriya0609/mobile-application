<?php

declare(strict_types=1);

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Headers: Content-Type');
header('Access-Control-Allow-Methods: POST, OPTIONS');

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    http_response_code(405);
    echo json_encode(['message' => 'Method not allowed']);
    exit;
}

$configPath = __DIR__ . '/config.php';
if (!file_exists($configPath)) {
    http_response_code(500);
    echo json_encode([
        'message' => 'Server configuration is missing',
    ]);
    exit;
}

$config = require $configPath;
$payload = json_decode(file_get_contents('php://input'), true);
if (!is_array($payload)) {
    http_response_code(400);
    echo json_encode(['message' => 'Invalid JSON request']);
    exit;
}

$name = trim((string) ($payload['name'] ?? ''));
$email = strtolower(trim((string) ($payload['email'] ?? '')));
$phone = trim((string) ($payload['phone'] ?? ''));
$password = (string) ($payload['password'] ?? '');

if (strlen($name) < 2) {
    http_response_code(422);
    echo json_encode(['message' => 'Please enter a valid name']);
    exit;
}

if (!filter_var($email, FILTER_VALIDATE_EMAIL)) {
    http_response_code(422);
    echo json_encode(['message' => 'Please enter a valid email']);
    exit;
}

$phoneDigits = preg_replace('/\D/', '', $phone) ?? '';
if (strlen($phoneDigits) < 7 || strlen($phoneDigits) > 15) {
    http_response_code(422);
    echo json_encode(['message' => 'Please enter a valid phone number']);
    exit;
}

if (strlen($password) < 8 ||
    !preg_match('/[A-Za-z]/', $password) ||
    !preg_match('/[0-9]/', $password)) {
    http_response_code(422);
    echo json_encode([
        'message' => 'Password must have at least 8 characters, one letter and one number',
    ]);
    exit;
}

try {
    $dsn = sprintf(
        'mysql:host=%s;port=%s;dbname=%s;charset=utf8mb4',
        $config['db_host'],
        $config['db_port'],
        $config['db_name']
    );
    $pdo = new PDO(
        $dsn,
        $config['db_user'],
        $config['db_password'],
        [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES => false,
        ]
    );

    $statement = $pdo->prepare(
        'SELECT id FROM parents WHERE email = :email LIMIT 1'
    );
    $statement->execute(['email' => $email]);
    if ($statement->fetch()) {
        http_response_code(409);
        echo json_encode(['message' => 'An account already exists for this email']);
        exit;
    }

    $statement = $pdo->prepare(
        'INSERT INTO parents (name, email, phone, password_hash)
         VALUES (:name, :email, :phone, :password_hash)'
    );
    $statement->execute([
        'name' => $name,
        'email' => $email,
        'phone' => $phone,
        'password_hash' => password_hash($password, PASSWORD_DEFAULT),
    ]);

    http_response_code(201);
    echo json_encode([
        'message' => 'Registration completed successfully',
        'parent_id' => $pdo->lastInsertId(),
    ]);
} catch (PDOException $exception) {
    error_log('Parent registration failed: ' . $exception->getMessage());
    http_response_code(500);
    echo json_encode(['message' => 'Registration could not be completed']);
}
