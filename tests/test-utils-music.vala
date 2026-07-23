using G4;

void test_find_first_letter () {
    assert (G4.find_first_letter ("123A") == 'A');
    assert (G4.find_first_letter ("  b") == 'b');
    assert (G4.find_first_letter ("中文") == '中'); // 中 is wide CJK
    assert (G4.find_first_letter ("123") == 0);
    assert (G4.find_first_letter ("") == 0);
}

void main (string[] args) {
    Test.init (ref args);

    Test.add_func ("/utils/music/find_first_letter", test_find_first_letter);

    Test.run ();
}
